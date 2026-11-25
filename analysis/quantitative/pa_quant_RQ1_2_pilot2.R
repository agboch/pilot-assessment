# ==============================================================================
# PILOTING ASSESSMENT PROJECT - PILOT 2 PIPELINE (RQ1 & RQ2 QUANTITATIVE)
#
# Meta-Research Protocol: Registered Report Stage 1
# Target Literature: Empirical Psychology Articles (2023 Level 1 & 2 Norwegian Register)
#
# Description:
#   This script executes data ingestion, standardization, integrity checks,
#   and quantitative meta-scientific analyses for Pilot Phase 2.
#
# Repository Directory Structure (relative to repo root 'pilot-assessment/'):
#   - Manual coding:  manual_data_extraction/data/pa_coding_form_raw_data_pilot2.csv
#   - Sample inputs:  analysis/quantitative/input_data/pa_sample_pilot2.csv
#                     analysis/quantitative/input_data/pa_sample_index_pilot2.csv
#   - Output folder:  results/pilot_results/output/pilot2/ (created automatically)
#
# Author: Meta-Research Analysis Team
# R Version: >= 4.4.0
# ==============================================================================


# ==============================================================================
# 0. SETUP & AUTOMATIC ROOT RESOLUTION                                      ====
# ==============================================================================
cat("\n==============================================================================\n")
cat("STEP 0: INITIALIZING ENVIRONMENT AND PATHS (PILOT 2)\n")
cat("==============================================================================\n\n")

find_repo_root <- function() {
  candidates <- character(0)
  if (requireNamespace("rstudioapi", quietly = TRUE) && rstudioapi::isAvailable()) {
    p <- rstudioapi::getActiveDocumentContext()$path
    if (nzchar(p)) candidates <- c(candidates, dirname(p))
  }
  args <- commandArgs(trailingOnly = FALSE)
  file_arg <- grep("^--file=", args, value = TRUE)
  if (length(file_arg) > 0) {
    candidates <- c(candidates, dirname(normalizePath(sub("^--file=", "", file_arg[1]))))
  }
  candidates <- c(candidates, getwd())
  
  for (start in unique(candidates)) {
    cur <- normalizePath(start, winslash = "/", mustWork = FALSE)
    for (i in 1:6) {
      if (dir.exists(file.path(cur, "manual_data_extraction")) &&
          dir.exists(file.path(cur, "results"))) {
        return(cur)
      }
      parent <- dirname(cur)
      if (parent == cur) break
      cur <- parent
    }
  }
  stop("Could not locate repository root (expected 'manual_data_extraction/' and 'results/').")
}

repo_root <- find_repo_root()
cat("Repository Root:", repo_root, "\n")

# Check required packages without mutating user library via install.packages()
required_packages <- c("tidyverse", "janitor", "scales", "binom")
missing_packages <- required_packages[!vapply(required_packages, requireNamespace, logical(1), quietly = TRUE)]
if (length(missing_packages) > 0) {
  stop(sprintf(
    "Missing required R packages: %s. Please install them before running this script.",
    paste(missing_packages, collapse = ", ")
  ))
}
invisible(lapply(required_packages, function(pkg) {
  suppressPackageStartupMessages(library(pkg, character.only = TRUE))
}))

set.seed(123)
options(scipen = 999)

# Verify directory paths
dir_manual_data <- file.path(repo_root, "manual_data_extraction", "data")
dir_input       <- file.path(repo_root, "analysis", "quantitative", "input_data")
dir_output      <- file.path(repo_root, "results", "pilot_results", "pilot2")

if (!dir.exists(dir_output)) {
  dir.create(dir_output, showWarnings = FALSE, recursive = TRUE)
  cat(sprintf("Created output directory: %s\n", dir_output))
}

# Helper 1: Standardize DOIs, stripping trailing punctuation and URL queries
normalize_doi <- function(doi_vec) {
  doi_vec %>%
    as.character() %>%
    stringr::str_trim() %>%
    stringr::str_to_lower() %>%
    stringr::str_extract("10\\.\\d{4,}/[^\\s?#\"'<>]+") %>%
    stringr::str_remove("[\\.,;:\\)\\]]+$") %>%
    stringr::str_remove("/$")
}

# Helper 2: Detect affirmative binary responses
is_affirmative <- function(x) {
  stringr::str_detect(
    stringr::str_trim(coalesce(as.character(x), "")),
    regex("^yes\\b", ignore_case = TRUE)
  )
}

# Helper 3: Detect explicit negation in Pilot 2 closed items (must never be overridden)
is_explicit_no <- function(x) {
  x_clean <- stringr::str_trim(coalesce(as.character(x), ""))
  stringr::str_detect(
    x_clean,
    regex("^(no\\b|not applicable\\b|it'?s not (explicitly )?stated|there'?s no statement|there is no|the article does not provide)", ignore_case = TRUE)
  )
}

# Helper 4: Detect substantive qualitative text responses
is_substantive_text <- function(x) {
  x_clean <- stringr::str_trim(as.character(x))
  !is.na(x_clean) &
    nzchar(x_clean) &
    !stringr::str_detect(x_clean, regex("^(no|not|none|n/a|na|test|nil|null)[\\s\\.,;:]*$", ignore_case = TRUE)) &
    !stringr::str_detect(x_clean, regex("^(no|not|none)\\b([\\s,;:-]+(explicitly|directly|clearly|stated|reported|mentioned|specified|provided|applicable|available|given|found|justified|justification|stopping|rule|reason|recruitment|method|similarity|purpose|sample|size|details?|info(rmation)?|not|no|is|was|were|are))*[\\s\\.,;:-]*$", ignore_case = TRUE)) &
    !stringr::str_detect(x_clean, regex("^not applicable\\b", ignore_case = TRUE)) &
    !stringr::str_detect(x_clean, regex("^(unclear|uncertain|absent|missing|cannot determine|it'?s not (explicitly )?stated|there'?s no statement|there is no|the article does not)", ignore_case = TRUE))
}

# Helper 5: Hierarchical Pilot 2 closed + open disclosure evaluator
evaluate_closed_open <- function(closed_col, stmt_col = NULL, cat_col = NULL, allow_inferred = TRUE) {
  closed_clean <- stringr::str_trim(coalesce(as.character(closed_col), ""))
  explicit_neg <- is_explicit_no(closed_clean)
  explicit_yes <- is_affirmative(closed_clean)
  
  is_partial <- !explicit_neg & !explicit_yes & nzchar(closed_clean) &
    !stringr::str_detect(closed_clean, regex("^(unclear|uncertain|n/a|na)$", ignore_case = TRUE))
  
  is_inferred_opt <- stringr::str_detect(closed_clean, regex("inferred|implicit", ignore_case = TRUE))
  
  has_stmt <- rep(FALSE, length(closed_clean))
  if (!is.null(stmt_col)) has_stmt <- has_stmt | is_substantive_text(stmt_col)
  if (!is.null(cat_col))  has_stmt <- has_stmt | is_substantive_text(cat_col)
  
  partial_ok <- if (allow_inferred) {
    is_partial & (has_stmt | is_substantive_text(closed_clean))
  } else {
    is_partial & !is_inferred_opt & (has_stmt | is_substantive_text(closed_clean))
  }
  
  dplyr::case_when(
    explicit_neg ~ FALSE,
    explicit_yes ~ TRUE,
    partial_ok   ~ TRUE,
    !nzchar(closed_clean) & has_stmt ~ TRUE,
    TRUE ~ FALSE
  )
}

# Helper 6: Verify genuinely declared open sharing (excludes upon-request & negations)
is_publicly_declared <- function(yn_col, stmt_col) {
  yn_clean   <- stringr::str_trim(coalesce(as.character(yn_col), ""))
  stmt_clean <- coalesce(as.character(stmt_col), "")
  (is_affirmative(yn_clean) | stringr::str_detect(yn_clean, regex("^link to available", ignore_case = TRUE))) &
    !stringr::str_detect(stmt_clean, regex("not been made (publicly )?available|upon (reasonable )?request", ignore_case = TRUE))
}

# Helper 7: Parse free-text coder duration entries into numeric minutes (warning-free)
parse_coder_minutes <- function(x) {
  x_low <- stringr::str_to_lower(stringr::str_trim(as.character(x)))
  dplyr::case_when(
    is.na(x_low) | !nzchar(x_low) ~ NA_real_,
    stringr::str_detect(x_low, "^\\d+(\\.\\d+)?$") ~ suppressWarnings(as.numeric(x_low)),
    stringr::str_detect(x_low, "^(\\d+):(\\d{2})$") ~ {
      parts <- stringr::str_match(x_low, "^(\\d+):(\\d{2})$")
      suppressWarnings(as.numeric(parts[, 2])) + suppressWarnings(as.numeric(parts[, 3])) / 60
    },
    stringr::str_detect(x_low, "sec|s\\b") & !stringr::str_detect(x_low, "min") ~
      suppressWarnings(as.numeric(stringr::str_extract(x_low, "\\d+(\\.\\d+)?"))) / 60,
    stringr::str_detect(x_low, "hour|hr") ~
      suppressWarnings(as.numeric(stringr::str_extract(x_low, "\\d+(\\.\\d+)?"))) * 60,
    TRUE ~ suppressWarnings(as.numeric(stringr::str_extract(x_low, "\\d+(\\.\\d+)?")))
  )
}


# ==============================================================================
# 1. DATA IMPORT                                                            ====
# ==============================================================================
cat("==============================================================================\n")
cat("STEP 1: IMPORTING RAW DATASETS (PILOT 2)\n")
cat("==============================================================================\n\n")

path_coding <- file.path(dir_manual_data, "pa_coding_form_raw_data_pilot2.csv")
path_sample <- file.path(dir_input,       "pa_sample_pilot2.csv")
path_index  <- file.path(dir_input,       "pa_sample_index_pilot2.csv")

if (!file.exists(path_coding) || !file.exists(path_sample) || !file.exists(path_index)) {
  stop(sprintf(
    "Missing input files. Checked:\n - %s\n - %s\n - %s",
    path_coding, path_sample, path_index
  ))
}

raw_coding <- readr::read_csv(path_coding, show_col_types = FALSE)
raw_sample <- readr::read_csv(path_sample, show_col_types = FALSE)
raw_index  <- readr::read_csv(path_index,  show_col_types = FALSE)

cat("Files successfully imported:\n")
cat(sprintf(" - Manual Coding Form:  %d rows x %d columns\n", nrow(raw_coding), ncol(raw_coding)))
cat(sprintf(" - Automated Metadata:  %d rows x %d columns\n", nrow(raw_sample), ncol(raw_sample)))
cat(sprintf(" - Sampling Frame Index:%d rows x %d columns\n\n", nrow(raw_index),  ncol(raw_index)))


# ==============================================================================
# 2. VALIDATED VARIABLE MAPPING FOR PILOT 2                                 ====
# ==============================================================================
cat("==============================================================================\n")
cat("STEP 2: CLEANING & MAPPING PILOT 2 CODING FORM\n")
cat("==============================================================================\n\n")

df_coding_clean <- raw_coding %>% clean_names()
cols <- names(df_coding_clean)

get_col_name <- function(patterns, col_pool = cols) {
  for (pat in patterns) {
    m <- grep(pat, col_pool, value = TRUE, ignore.case = TRUE)
    if (length(m) > 0) return(m[1])
  }
  return(NA_character_)
}

mapped_cols <- list(
  coder                            = get_col_name(c("^x?1_1_", "coder_initials")),
  doi_raw                          = get_col_name(c("^x?1_2_", "article_doi")),
  has_pilot_statement_raw          = get_col_name(c("^x?1_3_is_there_a_statement")),
  false_positive_reason_raw        = get_col_name(c("^x?1_3_1_")),
  pilot_separate_paper_ref         = get_col_name(c("^x?1_3_2_")),
  is_registered_report_manual      = get_col_name(c("^x?2_1_")),
  has_preregistration_manual       = get_col_name(c("^x?2_2_")),
  n_studies_manual                 = get_col_name(c("^x?2_3_")),
  study_type_manual                = get_col_name(c("^x?2_4_what_type")),
  empirical_study_type_manual      = get_col_name(c("^x?2_4_1_")),
  pilot_statement_text             = get_col_name(c("^x?3_1_")),
  pilot_term_used                  = get_col_name(c("^x?3_2_")),
  states_n_pilots                  = get_col_name(c("^x?3_3_does")),
  n_pilots_stated                  = get_col_name(c("^x?3_3_1_")),
  states_pilot_purpose             = get_col_name(c("^x?3_4_does")),
  pilot_purpose_statement          = get_col_name(c("^x?3_4_1_")),
  states_stopping_rule             = get_col_name(c("^x?3_5_does")),
  stopping_rule_statement          = get_col_name(c("^x?3_5_1_")),
  stopping_rule_category           = get_col_name(c("^x?3_5_2_")),
  states_how_procedure_decided     = get_col_name(c("^x?3_6_does")),
  procedure_decided_statement      = get_col_name(c("^x?3_6_1_")),
  states_pilot_sample_size         = get_col_name(c("^x?3_7_does")),
  pilot_sample_size_statement      = get_col_name(c("^x?3_7_1_")),
  states_sample_size_justification = get_col_name(c("^x?3_7_2_")),
  states_recruitment_method        = get_col_name(c("^x?3_8_does")),
  recruitment_method_statement     = get_col_name(c("^x?3_8_1_")),
  states_similarity_to_main        = get_col_name(c("^x?3_9_is")),
  similarity_to_main_statement     = get_col_name(c("^x?3_9_1_")),
  states_pilot_data_avail          = get_col_name(c("^x?4_1_does")),
  pilot_data_statement             = get_col_name(c("^x?4_1_1_")),
  pilot_data_accessible            = get_col_name(c("^x?4_1_2_")),
  states_pilot_code_avail          = get_col_name(c("^x?5_1_does")),
  pilot_code_statement             = get_col_name(c("^x?5_1_1_")),
  pilot_code_accessible            = get_col_name(c("^x?5_1_2_")),
  states_pilot_materials_avail     = get_col_name(c("^x?6_1_does")),
  pilot_materials_statement        = get_col_name(c("^x?6_1_1_")),
  pilot_materials_accessible       = get_col_name(c("^x?6_1_2_")),
  reports_pilot_results            = get_col_name(c("^x?7_1_does")),
  pilot_results_statement          = get_col_name(c("^x?7_1_1_")),
  pilot_results_combined           = get_col_name(c("^x?7_1_2_")),
  pilot_results_impact             = get_col_name(c("^x?7_1_3_")),
  funding_manual                   = get_col_name(c("^x?8_1_does")),
  funding_statement_manual         = get_col_name(c("^x?8_1_1_")),
  coi_manual                       = get_col_name(c("^x?8_2_does")),
  coi_statement_manual             = get_col_name(c("^x?8_2_1_")),
  is_best_practice                 = get_col_name(c("best_practice")),
  coder_time                       = get_col_name(c("^x?9_2_"))
)

# Fail loudly if any expected column failed to map
unmapped <- names(mapped_cols)[vapply(mapped_cols, is.na, logical(1))]
if (length(unmapped) > 0) {
  stop(sprintf("Column mapping failed for Pilot 2 variables: %s", paste(unmapped, collapse = ", ")))
}

df_manual_pre <- tibble(row_id = seq_len(nrow(df_coding_clean)))
for (var in names(mapped_cols)) {
  df_manual_pre[[var]] <- df_coding_clean[[mapped_cols[[var]]]]
}

df_manual_pre <- df_manual_pre %>%
  mutate(doi = normalize_doi(doi_raw))

n_test_dropped <- sum(is.na(df_manual_pre$doi) | df_manual_pre$doi == "test" | coalesce(df_manual_pre$coder, "") == "test")
df_manual_valid <- df_manual_pre %>%
  filter(!is.na(doi), doi != "test", coalesce(coder, "") != "test")

dup_dois <- df_manual_valid %>% count(doi) %>% filter(n > 1)
if (nrow(dup_dois) > 0) {
  warning(sprintf("Found %d duplicate DOIs in Pilot 2 coding; keeping first row per DOI.", nrow(dup_dois)))
}

df_manual <- df_manual_valid %>%
  distinct(doi, .keep_all = TRUE) %>%
  mutate(
    has_pilot_statement_clean = case_when(
      str_detect(coalesce(has_pilot_statement_raw, ""), regex("^yes", ignore_case = TRUE)) ~ "Yes",
      str_detect(coalesce(has_pilot_statement_raw, ""), regex("^no", ignore_case = TRUE))  ~ "No",
      TRUE ~ "Other"
    ),
    has_pilot = (has_pilot_statement_clean == "Yes")
  )

cat("Pilot 2 manual coding verified:\n")
cat(sprintf(" - Test/invalid rows excluded:      %d\n", n_test_dropped))
cat(sprintf(" - Duplicate DOIs collapsed:        %d\n", nrow(dup_dois)))
cat(sprintf(" - Valid unique articles coded:     %d\n", nrow(df_manual)))
cat(sprintf(" - Confirmed pilot study reports:   %d (%.1f%%)\n", sum(df_manual$has_pilot), mean(df_manual$has_pilot) * 100))
cat(sprintf(" - Non-pilot articles:              %d (%.1f%%)\n\n", sum(!df_manual$has_pilot), mean(!df_manual$has_pilot) * 100))


# ==============================================================================
# 3. MERGING DATASETS (MANUAL + AUTOMATED PIPELINE METADATA)                ====
# ==============================================================================
cat("==============================================================================\n")
cat("STEP 3: MERGING CODING AND PIPELINE METADATA (PILOT 2)\n")
cat("==============================================================================\n\n")

df_sample_clean <- raw_sample %>%
  mutate(doi = normalize_doi(doi)) %>%
  distinct(doi, .keep_all = TRUE)

df_index_clean <- raw_index %>%
  mutate(doi = normalize_doi(doi)) %>%
  distinct(doi, .keep_all = TRUE)

# Join integrity checks
unmatched_sample <- nrow(anti_join(df_manual, df_sample_clean, by = "doi"))
unmatched_index  <- nrow(anti_join(df_manual, df_index_clean, by = "doi"))
if (unmatched_sample > 0 || unmatched_index > 0) {
  warning(sprintf("Unmatched Pilot 2 manual DOIs -> sample: %d | index: %d", unmatched_sample, unmatched_index))
}

df_full_frame <- df_sample_clean %>%
  left_join(df_index_clean %>% select(doi, tei_file, keyword_hit, article_status), by = "doi") %>%
  left_join(
    df_manual %>% select(doi, coder, has_pilot, has_pilot_statement_clean,
                         false_positive_reason_raw, empirical_study_type_manual,
                         study_type_manual, n_studies_manual),
    by = "doi"
  )

df_coded_merged <- df_manual %>%
  left_join(df_sample_clean, by = "doi") %>%
  left_join(df_index_clean %>% select(doi, keyword_hit, article_status), by = "doi")

df_coded_merged <- df_coded_merged %>%
  mutate(
    sjr_tier = case_when(
      is.na(sjr)              ~ "Unknown / NA",
      sjr >= 1.5              ~ "High Citation Prestige (SJR >= 1.5)",
      sjr >= 1.0 & sjr < 1.5  ~ "Mid-High Prestige (1.0 <= SJR < 1.5)",
      TRUE                    ~ "Moderate/Low Prestige (SJR < 1.0)"
    ),
    top_tier = case_when(
      is.na(top_factor)                     ~ "Unknown / NA",
      top_factor >= 5                       ~ "High Openness Policy (TOP >= 5)",
      top_factor >= 1 & top_factor < 5      ~ "Moderate Policy (1 <= TOP < 5)",
      top_factor == 0                       ~ "No Formal Policy (TOP = 0)",
      TRUE                                  ~ "Unknown / NA"
    ),
    prestige_openness_grid = case_when(
      is.na(sjr) | is.na(top_factor)        ~ "Unknown / NA",
      sjr >= 1.0 & top_factor >= 5          ~ "High Prestige & High Openness",
      sjr >= 1.0 & top_factor < 5           ~ "High Prestige & Moderate/Low Openness",
      sjr < 1.0  & top_factor >= 5          ~ "Moderate Prestige & High Openness",
      sjr < 1.0  & top_factor < 5           ~ "Moderate Prestige & Moderate/Low Openness",
      TRUE                                  ~ "Unknown / NA"
    )
  )

df_pilots <- df_coded_merged %>% filter(has_pilot == TRUE)

cat("Analytical cohorts established:\n")
cat(sprintf(" - Population sampling frame:  %d articles\n", nrow(df_full_frame)))
cat(sprintf(" - Manually screened cohort:   %d articles (keyword_hit==TRUE: %d; FALSE: %d)\n",
            nrow(df_coded_merged),
            sum(df_coded_merged$keyword_hit == TRUE, na.rm = TRUE),
            sum(df_coded_merged$keyword_hit == FALSE, na.rm = TRUE)))
cat(sprintf(" - Confirmed pilot sub-cohort: %d articles (RQ2 Baseline)\n\n", nrow(df_pilots)))


# ==============================================================================
# 4. RQ1: PREVALENCE ESTIMATES & SUBGROUPS (PILOT 2)                        ====
# ==============================================================================
cat("==============================================================================\n")
cat("STEP 4: RQ1 QUANTITATIVE PREVALENCE ESTIMATION (PILOT 2)\n")
cat("==============================================================================\n\n")

# --- 4.1 Sample-Level Confirmation Rate ---
n_coded <- nrow(df_coded_merged)
n_pilots_found <- sum(df_coded_merged$has_pilot)
ci_coded <- binom::binom.confint(n_pilots_found, n_coded, method = "wilson")

cat("A. KEYWORD-HIT SCREEN CONFIRMATION RATE (Sample Level):\n")
cat(sprintf("   Confirmed Pilots: %d / %d\n", n_pilots_found, n_coded))
cat(sprintf("   Prevalence:       %.2f%% (95%% Wilson CI: [%.2f%%, %.2f%%])\n\n",
            ci_coded$mean * 100, ci_coded$lower * 100, ci_coded$upper * 100))

# --- 4.2 Population Extrapolation across Full 2023 Frame ---
# Note: In Pilot 2, pa_sample_index_pilot2.csv contains 718 in-text keyword hits (15.49%).
# An earlier Zotero parsing stage identified 714 hits (15.40%), which was cited in the Stage 1 text.
# We report both benchmarks transparently below.
n_frame_total <- nrow(df_full_frame)                                      # 4,635
n_hits_index  <- sum(df_full_frame$keyword_hit == TRUE, na.rm = TRUE)     # 718
n_hits_text   <- 714                                                      # 714 (manuscript text benchmark)

hit_rate_index <- n_hits_index / n_frame_total                            # 15.49%
hit_rate_text  <- n_hits_text  / n_frame_total                            # 15.40%

pop_est_index_mean  <- hit_rate_index * ci_coded$mean
pop_est_index_lower <- hit_rate_index * ci_coded$lower
pop_est_index_upper <- hit_rate_index * ci_coded$upper

pop_est_text_mean   <- hit_rate_text * ci_coded$mean
pop_est_text_lower  <- hit_rate_text * ci_coded$lower
pop_est_text_upper  <- hit_rate_text * ci_coded$upper

rq1_overall_summary <- tibble(
  Scope = c(
    "Keyword-Hit Sample Confirmation Rate",
    "Extrapolated Prevalence (Final In-Text Index Hits: 718)",
    "Extrapolated Prevalence (Manuscript Benchmark Hits: 714)"
  ),
  Numerator_Count   = c(n_pilots_found, n_hits_index, n_hits_text),
  Denominator_Count = c(n_coded, n_frame_total, n_frame_total),
  Stage1_Hit_Rate   = c(NA_real_, hit_rate_index, hit_rate_text),
  Stage2_Conf_Rate  = c(ci_coded$mean, ci_coded$mean, ci_coded$mean),
  Prevalence_Est    = c(ci_coded$mean, pop_est_index_mean, pop_est_text_mean),
  CI_Lower_95       = c(ci_coded$lower, pop_est_index_lower, pop_est_text_lower),
  CI_Upper_95       = c(ci_coded$upper, pop_est_index_upper, pop_est_text_upper)
)

cat("B. POPULATION-LEVEL PREVALENCE ESTIMATE (Full 2023 Frame, N = 4,635):\n")
print(as.data.frame(rq1_overall_summary))
cat("\n")

# --- 4.3 Screening False-Positive Attrition Audit ---
cat("C. FALSE POSITIVE ATTRITION BREAKDOWN:\n")
rq1_false_positives <- df_coded_merged %>%
  filter(has_pilot == FALSE) %>%
  count(false_positive_reason_raw, sort = TRUE, name = "count") %>%
  mutate(percentage = scales::percent(count / sum(count), accuracy = 0.1))

print(as.data.frame(rq1_false_positives[1:min(10, nrow(rq1_false_positives)), ]))
cat("\n")

# --- 4.4 Subgroup Stratification Engine ---
calc_subgroup_rq1 <- function(data, group_col, min_n = 1) {
  data %>%
    filter(!is.na({{ group_col }})) %>%
    group_by({{ group_col }}) %>%
    summarise(
      total_articles = n(),
      pilot_reports  = sum(has_pilot == TRUE),
      prevalence     = pilot_reports / total_articles,
      ci_lower_num   = binom::binom.confint(pilot_reports, total_articles, method = "wilson")$lower,
      ci_upper_num   = binom::binom.confint(pilot_reports, total_articles, method = "wilson")$upper,
      percentage     = scales::percent(prevalence, accuracy = 0.1),
      ci_lower       = scales::percent(ci_lower_num, accuracy = 0.1),
      ci_upper       = scales::percent(ci_upper_num, accuracy = 0.1),
      ci_95          = paste0("[", ci_lower, ", ", ci_upper, "]"),
      .groups        = "drop"
    ) %>%
    filter(total_articles >= min_n) %>%
    arrange(desc(prevalence), desc(total_articles))
}

rq1_by_country      <- calc_subgroup_rq1(df_coded_merged, first_author_country, min_n = 3)
rq1_by_registration <- calc_subgroup_rq1(df_coded_merged, registration_any)
rq1_by_funding      <- calc_subgroup_rq1(df_coded_merged, funding_category)
rq1_by_coi          <- calc_subgroup_rq1(df_coded_merged, coi_category)
rq1_by_sjr          <- calc_subgroup_rq1(df_coded_merged, sjr_tier)
rq1_by_top          <- calc_subgroup_rq1(df_coded_merged, top_tier)
rq1_by_grid         <- calc_subgroup_rq1(df_coded_merged, prestige_openness_grid)

cat("D. SUBGROUP PREVALENCE PREVIEWS:\n")
cat("1. By Registration Status:\n")
print(as.data.frame(rq1_by_registration))
cat("\n2. By Funding Status (Automated Pipeline):\n")
print(as.data.frame(rq1_by_funding))
cat("\n3. By Conflict of Interest Category:\n")
print(as.data.frame(rq1_by_coi))
cat("\n")

# --- 4.5 Continuous Metric Comparisons (SJR & TOP Factor by Pilot Presence) ---
continuous_journal_metrics <- df_coded_merged %>%
  group_by(has_pilot) %>%
  summarise(
    total_articles = n(),
    mean_sjr       = mean(sjr, na.rm = TRUE),
    median_sjr     = median(sjr, na.rm = TRUE),
    sd_sjr         = sd(sjr, na.rm = TRUE),
    mean_top       = mean(top_factor, na.rm = TRUE),
    median_top     = median(top_factor, na.rm = TRUE),
    sd_top         = sd(top_factor, na.rm = TRUE),
    .groups        = "drop"
  )

cat("4. Continuous Journal Metrics across Pilot Presence:\n")
print(as.data.frame(continuous_journal_metrics))
cat("\n")


# ==============================================================================
# 5. RQ2: QUANTITATIVE PILOT REPORTING PRACTICES (PILOT 2)                   ====
# ==============================================================================
cat("==============================================================================\n")
cat(sprintf("STEP 5: RQ2 METHODOLOGICAL REPORTING & OPEN SCIENCE PRACTICES (N = %d)\n", nrow(df_pilots)))
cat("==============================================================================\n\n")

n_p <- nrow(df_pilots)

# --- 5.1 Statement Length (Words & Characters) ---
df_pilots <- df_pilots %>%
  mutate(
    statement_clean      = stringr::str_trim(as.character(pilot_statement_text)),
    statement_char_count = if_else(!is.na(statement_clean) & nzchar(statement_clean), nchar(statement_clean), NA_integer_),
    statement_word_count = if_else(!is.na(statement_clean) & nzchar(statement_clean), stringr::str_count(statement_clean, "\\S+"), NA_integer_)
  )

statement_metrics_tbl <- tibble(
  Metric = c("Statement Character Count", "Statement Word Count"),
  N      = c(sum(!is.na(df_pilots$statement_char_count)), sum(!is.na(df_pilots$statement_word_count))),
  Mean   = c(mean(df_pilots$statement_char_count, na.rm = TRUE), mean(df_pilots$statement_word_count, na.rm = TRUE)),
  SD     = c(sd(df_pilots$statement_char_count, na.rm = TRUE),   sd(df_pilots$statement_word_count, na.rm = TRUE)),
  Median = c(median(df_pilots$statement_char_count, na.rm = TRUE), median(df_pilots$statement_word_count, na.rm = TRUE)),
  IQR    = c(IQR(df_pilots$statement_char_count, na.rm = TRUE),    IQR(df_pilots$statement_word_count, na.rm = TRUE)),
  Min    = c(min(df_pilots$statement_char_count, na.rm = TRUE),    min(df_pilots$statement_word_count, na.rm = TRUE)),
  Max    = c(max(df_pilots$statement_char_count, na.rm = TRUE),    max(df_pilots$statement_word_count, na.rm = TRUE))
)

cat("A. PILOT STATEMENT LENGTH DESCRIPTIVES:\n")
print(as.data.frame(statement_metrics_tbl))
cat("\n")

# --- 5.2 Terminology Breakdown ---
# Fixed regex bug: strip parenthetical form descriptions before splitting on semicolon delimiter ';'
terminology_tbl <- df_pilots %>%
  mutate(
    term_clean = coalesce(as.character(pilot_term_used), "") %>%
      stringr::str_replace_all(fixed("“Pilot*” (study, experiment, test or similar; piloting; piloted)"), "Pilot*") %>%
      stringr::str_replace_all(fixed("“Preliminary” (study, experiment, test or similar)"), "Preliminary") %>%
      stringr::str_replace_all(fixed("“Feasibility” (study, experiment, test or similar)"), "Feasibility") %>%
      stringr::str_remove_all("“|”|\"|‘|’") %>%
      stringr::str_trim()
  ) %>%
  tidyr::separate_rows(term_clean, sep = ";\\s*") %>%
  mutate(term_clean = stringr::str_trim(term_clean)) %>%
  filter(nzchar(term_clean)) %>%
  mutate(
    term_standardized = case_when(
      str_detect(term_clean, regex("^pilot\\*?$|^pilot\\b", ignore_case = TRUE)) ~ "Pilot*",
      str_detect(term_clean, regex("^preliminar", ignore_case = TRUE))            ~ "Preliminary",
      str_detect(term_clean, regex("^feasib", ignore_case = TRUE))                ~ "Feasibility",
      str_detect(term_clean, regex("pre-?test", ignore_case = TRUE))              ~ "Pretest / Pre-testing",
      str_detect(term_clean, regex("proof.of.concept", ignore_case = TRUE))       ~ "Proof-of-concept",
      TRUE ~ "Other author-defined term"
    )
  ) %>%
  distinct(doi, term_standardized) %>%
  count(term_standardized, sort = TRUE, name = "mentions") %>%
  mutate(adoption_rate = scales::percent(mentions / n_p, accuracy = 0.1))

cat("B. STANDARDIZED PILOT TERMINOLOGY FREQUENCIES:\n")
print(as.data.frame(terminology_tbl))
cat("\n")

# --- 5.3 Methodological Details Disclosure Rates ---
# Hierarchical evaluation respecting explicit negative choices in closed survey items
method_details_tbl <- tibble(
  Methodological_Element = c(
    "Pilot Volume / Count Stated",
    "Piloting Purpose Stated",
    "Procedure Decision Stated",
    "Sample Size Stated",
    "Sample Size Justified",
    "Recruitment Method Stated",
    "Stopping Rule Stated",
    "Similarity to Main Study Stated"
  ),
  Disclosed_Count = c(
    sum(is_affirmative(df_pilots$states_n_pilots) | 
          (!is.na(df_pilots$n_pilots_stated) & !str_detect(coalesce(df_pilots$states_n_pilots, ""), regex("^no", ignore_case = TRUE)))),
    sum(evaluate_closed_open(df_pilots$states_pilot_purpose, df_pilots$pilot_purpose_statement)),
    sum(evaluate_closed_open(df_pilots$states_how_procedure_decided, df_pilots$procedure_decided_statement)),
    sum(evaluate_closed_open(df_pilots$states_pilot_sample_size, df_pilots$pilot_sample_size_statement)),
    sum(is_substantive_text(df_pilots$states_sample_size_justification)),
    sum(evaluate_closed_open(df_pilots$states_recruitment_method, df_pilots$recruitment_method_statement)),
    sum(evaluate_closed_open(df_pilots$states_stopping_rule, df_pilots$stopping_rule_statement, df_pilots$stopping_rule_category)),
    sum(evaluate_closed_open(df_pilots$states_similarity_to_main, df_pilots$similarity_to_main_statement))
  ),
  Total_Pilots = n_p
) %>%
  mutate(Disclosure_Rate = scales::percent(Disclosed_Count / Total_Pilots, accuracy = 0.1))

cat("C. METHODOLOGICAL DETAILS DISCLOSURE RATES:\n")
print(as.data.frame(method_details_tbl))
cat("\n")

# --- 5.4 Open Science Artifact Sharing Practices ---
open_science_tbl <- tibble(
  Artifact = c("Pilot Data", "Analysis Scripts/Code", "Materials & Methods"),
  Any_Statement_Yes = c(
    sum(is_affirmative(df_pilots$states_pilot_data_avail) | str_detect(coalesce(df_pilots$states_pilot_data_avail, ""), regex("^link to", ignore_case = TRUE))),
    sum(is_affirmative(df_pilots$states_pilot_code_avail) | str_detect(coalesce(df_pilots$states_pilot_code_avail, ""), regex("^link to", ignore_case = TRUE))),
    sum(is_affirmative(df_pilots$states_pilot_materials_avail) | str_detect(coalesce(df_pilots$states_pilot_materials_avail, ""), regex("^link to", ignore_case = TRUE)))
  ),
  Declared_Publicly_Available = c(
    sum(is_publicly_declared(df_pilots$states_pilot_data_avail, df_pilots$pilot_data_statement)),
    sum(is_publicly_declared(df_pilots$states_pilot_code_avail, df_pilots$pilot_code_statement)),
    sum(is_publicly_declared(df_pilots$states_pilot_materials_avail, df_pilots$pilot_materials_statement))
  ),
  Total_Pilots = n_p
) %>%
  mutate(
    Public_Sharing_Rate = scales::percent(Declared_Publicly_Available / Total_Pilots, accuracy = 0.1),
    Login_Free_Accessible = c(
      sum(is_publicly_declared(df_pilots$states_pilot_data_avail, df_pilots$pilot_data_statement) &
            is_affirmative(df_pilots$pilot_data_accessible)),
      sum(is_publicly_declared(df_pilots$states_pilot_code_avail, df_pilots$pilot_code_statement) &
            is_affirmative(df_pilots$pilot_code_accessible)),
      sum(is_publicly_declared(df_pilots$states_pilot_materials_avail, df_pilots$pilot_materials_statement) &
            is_affirmative(df_pilots$pilot_materials_accessible))
    ),
    Login_Free_Rate = scales::percent(Login_Free_Accessible / Total_Pilots, accuracy = 0.1)
  )

classify_sharing_method <- function(stmt) {
  s <- coalesce(as.character(stmt), "")
  case_when(
    !nzchar(str_trim(s)) ~ NA_character_,
    str_detect(s, regex("not been made", ignore_case = TRUE)) ~ "Explicitly not available",
    str_detect(s, regex("upon (reasonable )?request", ignore_case = TRUE)) ~ "Upon request from authors",
    str_detect(s, regex("third-party repository|osf|github|figshare", ignore_case = TRUE)) ~ "Online third-party repository",
    str_detect(s, regex("supplementary|appendix", ignore_case = TRUE)) ~ "Journal supplementary materials / appendix",
    str_detect(s, regex("website", ignore_case = TRUE)) ~ "Personal or institutional website",
    TRUE ~ "Other / unclear"
  )
}

sharing_methods_tbl <- bind_rows(
  df_pilots %>% filter(is_affirmative(states_pilot_data_avail) | str_detect(coalesce(states_pilot_data_avail, ""), regex("^link to", ignore_case = TRUE))) %>%
    transmute(Artifact = "Pilot Data", Method = classify_sharing_method(pilot_data_statement)),
  df_pilots %>% filter(is_affirmative(states_pilot_code_avail) | str_detect(coalesce(states_pilot_code_avail, ""), regex("^link to", ignore_case = TRUE))) %>%
    transmute(Artifact = "Analysis Scripts/Code", Method = classify_sharing_method(pilot_code_statement)),
  df_pilots %>% filter(is_affirmative(states_pilot_materials_avail) | str_detect(coalesce(states_pilot_materials_avail, ""), regex("^link to", ignore_case = TRUE))) %>%
    transmute(Artifact = "Materials & Methods", Method = classify_sharing_method(pilot_materials_statement))
) %>%
  count(Artifact, Method, sort = TRUE, name = "count") %>%
  mutate(percentage_of_all_pilots = scales::percent(count / n_p, accuracy = 0.1))

cat("D. OPEN SCIENCE ARTIFACT SHARING PRACTICES:\n")
print(as.data.frame(open_science_tbl))
cat("\n")

# --- 5.5 Results Disclosure & Integration ---
results_integration_tbl <- tibble(
  Dimension = c(
    "Pilot Results/Outcomes Reported",
    "Pilot Data or Results Combined with Main Study",
    "Pilot Impact on Main Study Stated",
    "Exemplary / Best Practice Reporting Identified"
  ),
  Count = c(
    sum(is_affirmative(df_pilots$reports_pilot_results) | is_substantive_text(df_pilots$pilot_results_statement)),
    sum(is_affirmative(df_pilots$pilot_results_combined)),
    sum(is_substantive_text(df_pilots$pilot_results_impact)),
    sum(is_affirmative(df_pilots$is_best_practice))
  ),
  Total_Pilots = n_p
) %>%
  mutate(Percentage = scales::percent(Count / Total_Pilots, accuracy = 0.1))

cat("E. RESULTS DISCLOSURE & SAMPLE INTEGRATION:\n")
print(as.data.frame(results_integration_tbl))
cat("\n")

# --- 5.6 Composite Pilot Reporting Detail Score (0 - 8 scale) ---
df_pilots <- df_pilots %>%
  mutate(
    score_purpose   = as.integer(evaluate_closed_open(states_pilot_purpose, pilot_purpose_statement)),
    score_procedure = as.integer(evaluate_closed_open(states_how_procedure_decided, procedure_decided_statement)),
    score_n         = as.integer(evaluate_closed_open(states_pilot_sample_size, pilot_sample_size_statement)),
    score_n_just    = as.integer(is_substantive_text(states_sample_size_justification)),
    score_stopping  = as.integer(evaluate_closed_open(states_stopping_rule, stopping_rule_statement, stopping_rule_category)),
    score_data      = as.integer(is_publicly_declared(states_pilot_data_avail, pilot_data_statement)),
    score_materials = as.integer(
      is_publicly_declared(states_pilot_materials_avail, pilot_materials_statement) |
        is_publicly_declared(states_pilot_code_avail, pilot_code_statement)
    ),
    score_results   = as.integer(is_affirmative(reports_pilot_results) | is_substantive_text(pilot_results_statement)),
    
    pilot_detail_score = score_purpose + score_procedure + score_n + score_n_just +
      score_stopping + score_data + score_materials + score_results
  )

detail_score_dist <- df_pilots %>%
  summarise(
    Mean_Score      = mean(pilot_detail_score),
    SD_Score        = sd(pilot_detail_score),
    Median_Score    = median(pilot_detail_score),
    IQR_Score       = IQR(pilot_detail_score),
    Min_Score       = min(pilot_detail_score),
    Max_Score       = max(pilot_detail_score),
    Pct_Ge_6_Score  = scales::percent(mean(pilot_detail_score >= 6), accuracy = 0.1)
  )

detail_score_frequencies <- df_pilots %>%
  count(pilot_detail_score, name = "count") %>%
  mutate(percentage = scales::percent(count / sum(count), accuracy = 0.1))

cat("F. COMPOSITE PILOT DETAIL SCORE SUMMARY (0 - 8 Scale):\n")
print(as.data.frame(detail_score_dist))
cat("\nScore Frequency Distribution:\n")
print(as.data.frame(detail_score_frequencies))
cat("\n")

# --- 5.7 Empirical Study Designs & Coder Timing within Confirmed Pilots ---
pilot_study_types_tbl <- df_pilots %>%
  filter(!is.na(empirical_study_type_manual)) %>%
  tidyr::separate_rows(empirical_study_type_manual, sep = ";\\s*") %>%
  mutate(empirical_study_type_manual = stringr::str_trim(empirical_study_type_manual)) %>%
  filter(nzchar(empirical_study_type_manual)) %>%
  distinct(doi, empirical_study_type_manual) %>%
  count(empirical_study_type_manual, sort = TRUE, name = "count") %>%
  mutate(proportion_of_pilots = scales::percent(count / n_p, accuracy = 0.1))

coder_time_tbl <- df_coded_merged %>%
  mutate(coder_minutes = parse_coder_minutes(coder_time)) %>%
  group_by(has_pilot) %>%
  summarise(
    n_total       = n(),
    n_time_logged = sum(!is.na(coder_minutes)),
    mean_min      = mean(coder_minutes, na.rm = TRUE),
    sd_min        = sd(coder_minutes, na.rm = TRUE),
    median_min    = median(coder_minutes, na.rm = TRUE),
    iqr_min       = IQR(coder_minutes, na.rm = TRUE),
    .groups       = "drop"
  )


# ==============================================================================
# 6. EXPORT CLEAN ASSETS TO 'results/pilot_results/output/pilot2/'          ====
# ==============================================================================
cat("==============================================================================\n")
cat("STEP 6: EXPORTING CLEAN DATASETS AND TABLES TO OUTPUT FOLDER (PILOT 2)\n")
cat("==============================================================================\n\n")

# 1. Analytic Datasets
readr::write_csv(df_pilots,       file.path(dir_output, "pilot2_clean_rq1_rq2_pilots_only.csv"))
readr::write_csv(df_coded_merged, file.path(dir_output, "pilot2_clean_all_coded_articles.csv"))
readr::write_csv(df_full_frame,   file.path(dir_output, "pilot2_clean_full_sampling_frame.csv"))

# 2. RQ1 Prevalence Tables
readr::write_csv(rq1_overall_summary,        file.path(dir_output, "rq1_overall_prevalence_summary.csv"))
readr::write_csv(rq1_by_country,             file.path(dir_output, "rq1_summary_by_country.csv"))
readr::write_csv(rq1_by_registration,        file.path(dir_output, "rq1_summary_by_registration.csv"))
readr::write_csv(rq1_by_funding,             file.path(dir_output, "rq1_summary_by_funding.csv"))
readr::write_csv(rq1_by_coi,                 file.path(dir_output, "rq1_summary_by_coi.csv"))
readr::write_csv(rq1_by_sjr,                 file.path(dir_output, "rq1_summary_by_sjr.csv"))
readr::write_csv(rq1_by_top,                 file.path(dir_output, "rq1_summary_by_top_factor.csv"))
readr::write_csv(rq1_by_grid,                file.path(dir_output, "rq1_summary_by_prestige_openness_grid.csv"))
readr::write_csv(continuous_journal_metrics, file.path(dir_output, "rq1_journal_metrics_continuous_summary.csv"))
readr::write_csv(rq1_false_positives,        file.path(dir_output, "rq1_false_positives_audit.csv"))

# 3. RQ2 Reporting, Open Science & Feasibility Tables
readr::write_csv(statement_metrics_tbl,    file.path(dir_output, "rq2_pilot_statement_length_metrics.csv"))
readr::write_csv(terminology_tbl,          file.path(dir_output, "rq2_pilot_terminology_frequencies.csv"))
readr::write_csv(method_details_tbl,       file.path(dir_output, "rq2_methodological_reporting_table.csv"))
readr::write_csv(open_science_tbl,         file.path(dir_output, "rq2_open_science_sharing_table.csv"))
readr::write_csv(sharing_methods_tbl,      file.path(dir_output, "rq2_open_science_sharing_methods.csv"))
readr::write_csv(results_integration_tbl,  file.path(dir_output, "rq2_results_and_integration_table.csv"))
readr::write_csv(detail_score_dist,        file.path(dir_output, "rq2_detail_score_distribution.csv"))
readr::write_csv(detail_score_frequencies, file.path(dir_output, "rq2_detail_score_frequencies.csv"))
readr::write_csv(pilot_study_types_tbl,    file.path(dir_output, "rq2_pilot_study_types.csv"))
readr::write_csv(coder_time_tbl,           file.path(dir_output, "pilot2_coder_duration_summary.csv"))

# 4. Computational Reproducibility Audit Log (safe sink)
sink(file.path(dir_output, "session_info_pilot2.txt"))
tryCatch({
  cat("==============================================================================\n")
  cat("PILOTING ASSESSMENT PROJECT: PILOT 2 REPRODUCIBILITY AUDIT TRAIL\n")
  cat("Generated:", format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"), "\n")
  cat("System Locale:", Sys.getlocale(), "\n")
  cat("==============================================================================\n\n")
  print(sessionInfo())
}, finally = sink())

cat(sprintf("All quantitative analysis assets for Pilot 2 exported to '%s'.\n\n", dir_output))
cat("==============================================================================\n")
cat("PIPELINE EXECUTION COMPLETE FOR PILOT 2!\n")
cat("==============================================================================\n")