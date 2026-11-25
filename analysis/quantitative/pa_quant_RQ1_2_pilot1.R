# ==============================================================================
# PILOTING ASSESSMENT PROJECT - PILOT 1 PIPELINE (RQ1 & RQ2 QUANTITATIVE)
#
# Meta-Research Protocol: Registered Report Stage 1
# Target Literature: Empirical Psychology Articles (2022 Level 2 Norwegian Register)
#
# Description:
#   This script executes data ingestion, standardization, integrity checks,
#   and quantitative meta-scientific analyses for Pilot Phase 1.
#
# Repository Directory Structure (relative to repo root 'pilot-assessment/'):
#   - Manual coding:  manual_data_extraction/data/pa_coding_form_raw_data_pilot1.csv
#   - Sample inputs:  analysis/quantitative/input_data/pa_sample_pilot1.csv
#                     analysis/quantitative/input_data/pa_sample_index_pilot1.csv
#   - Output folder:  results/pilot_results/output/pilot1/ (created automatically)
#
# Author: Meta-Research Analysis Team
# R Version: >= 4.4.0
# ==============================================================================


# ==============================================================================
# 0. SETUP & ENVIRONMENT INITIALIZATION                                     ====
# ==============================================================================
cat("\n==============================================================================\n")
cat("STEP 0: INITIALIZING ENVIRONMENT AND DIRECTORY STRUCTURE (PILOT 1)\n")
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

# [UPDATED] Check required packages without mutating user library via install.packages()
# Unused 'countrycode' removed from Pilot 1 dependencies.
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
dir_output      <- file.path(repo_root, "results", "pilot_results", "pilot1")

if (!dir.exists(dir_output)) {
  dir.create(dir_output, showWarnings = FALSE, recursive = TRUE)
  cat(sprintf("Created output directory: %s\n", dir_output))
}

# [UPDATED] Helper 1: Standardize DOIs, stripping trailing punctuation and URL queries
normalize_doi <- function(doi_vec) {
  doi_vec %>%
    as.character() %>%
    stringr::str_trim() %>%
    stringr::str_to_lower() %>%
    stringr::str_extract("10\\.\\d{4,}/[^\\s?#\"'<>]+") %>%
    stringr::str_remove("[\\.,;:\\)\\]]+$") %>%
    stringr::str_remove("/$")
}

# [UPDATED] Helper 2: Detect affirmative binary responses with leading whitespace trimming
is_affirmative <- function(x) {
  stringr::str_detect(
    stringr::str_trim(coalesce(as.character(x), "")),
    regex("^yes\\b", ignore_case = TRUE)
  )
}

# [UPDATED] Helper 3: Detect substantive qualitative text responses
# Excludes empty strings, explicit negations (including 'not justified', 'uncertain',
# 'No, not stated', 'It is not explicitly stated'), while retaining valid supplement notes.
is_substantive_text <- function(x) {
  x_clean <- stringr::str_trim(as.character(x))
  !is.na(x_clean) &
    nzchar(x_clean) &
    !stringr::str_detect(x_clean, regex("^(no|not|none|n/a|na|test|nil|null)[\\s\\.,;:]*$", ignore_case = TRUE)) &
    !stringr::str_detect(x_clean, regex("^(no|not|none)\\b([\\s,;:-]+(explicitly|directly|clearly|stated|reported|mentioned|specified|provided|applicable|available|given|found|justified|justification|stopping|rule|reason|recruitment|method|similarity|purpose|sample|size|details?|info(rmation)?|not|no|is|was|were|are))*[\\s\\.,;:-]*$", ignore_case = TRUE)) &
    !stringr::str_detect(x_clean, regex("^not applicable\\b", ignore_case = TRUE)) &
    !stringr::str_detect(x_clean, regex("^(unclear|uncertain|absent|missing|cannot determine|it'?s not (explicitly )?stated|there'?s no statement|there is no|the article does not)", ignore_case = TRUE))
}

# [NEW] Helper 4: Verify genuinely declared open sharing (excludes explicit non-availability & upon-request)
is_publicly_declared <- function(yn_col, stmt_col) {
  stmt_clean <- coalesce(as.character(stmt_col), "")
  is_affirmative(yn_col) &
    !stringr::str_detect(stmt_clean, regex("not been made (publicly )?available|upon (reasonable )?request", ignore_case = TRUE))
}

# [NEW] Helper 5: Parse free-text coder duration entries into numeric minutes
parse_coder_minutes <- function(x) {
  x_low <- stringr::str_to_lower(stringr::str_trim(as.character(x)))
  dplyr::case_when(
    is.na(x_low) | !nzchar(x_low) ~ NA_real_,
    stringr::str_detect(x_low, "^\\d+(\\.\\d+)?$") ~ suppressWarnings(as.numeric(x_low)),
    stringr::str_detect(x_low, "^(\\d+):(\\d{2})$") ~ {
      parts <- stringr::str_match(x_low, "^(\\d+):(\\d{2})$")
      as.numeric(parts[, 2]) + as.numeric(parts[, 3]) / 60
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
cat("STEP 1: IMPORTING RAW PIPELINE DATASETS\n")
cat("==============================================================================\n\n")

path_coding <- file.path(dir_manual_data, "pa_coding_form_raw_data_pilot1.csv")
path_sample <- file.path(dir_input,       "pa_sample_pilot1.csv")
path_index  <- file.path(dir_input,       "pa_sample_index_pilot1.csv")

if (!file.exists(path_coding) || !file.exists(path_sample) || !file.exists(path_index)) {
  stop(sprintf(
    "Missing input files. Checked:\n - %s\n - %s\n - %s",
    path_coding, path_sample, path_index
  ))
}

raw_coding <- readr::read_csv(path_coding, show_col_types = FALSE)
raw_sample <- readr::read_csv(path_sample, show_col_types = FALSE)
raw_index  <- readr::read_csv(path_index,  show_col_types = FALSE)

cat("Datasets imported successfully:\n")
cat(sprintf(" - Manual Coding Form:  %d rows x %d columns\n", nrow(raw_coding), ncol(raw_coding)))
cat(sprintf(" - Automated Metadata:  %d rows x %d columns\n", nrow(raw_sample), ncol(raw_sample)))
cat(sprintf(" - Sampling Frame Index:%d rows x %d columns\n\n", nrow(raw_index),  ncol(raw_index)))


# ==============================================================================
# 2. DATA CLEANING & STANDARDIZATION (MANUAL CODING)                        ====
# ==============================================================================
cat("==============================================================================\n")
cat("STEP 2: CLEANING AND STANDARDIZING MANUAL CODING\n")
cat("==============================================================================\n\n")

df_manual_pre <- raw_coding %>%
  clean_names() %>%
  rename(
    coder                            = x1_1_coder_initials,
    doi_raw                          = x1_2_article_doi,
    has_pilot_statement_raw          = x1_3_is_there_a_statement_in_the_article_that_there_was_a_pilot_study_conducted,
    false_positive_reason_raw        = x1_3_1_if_there_is_no_pilot_study_reported_in_the_article_what_did_the_keyword_pilot_preliminary_study_or_feasibility_study_refer_to,
    is_registered_report_manual      = x2_1_is_the_article_a_registered_report,
    has_preregistration_manual       = x2_2_does_the_article_state_whether_or_not_reported_study_studies_were_preregistered,
    n_studies_manual                 = x2_3_how_many_studies_does_the_article_report,
    study_type_manual                = x2_4_what_type_of_study_ies_are_being_reported,
    empirical_study_type_manual      = x2_4_1_if_the_article_reports_empirical_data_what_type_of_empirical_data_study_is_being_reported,
    pilot_statement_text             = x3_1_how_does_the_article_state_that_there_was_a_pilot_study_conducted,
    pilot_term_used                  = x3_2_how_is_the_pilot_study_referred_to_in_the_article,
    states_n_pilots                  = x3_3_does_the_article_state_how_many_pilots_have_been_conducted,
    n_pilots_stated                  = x3_3_1_if_there_is_a_statement_about_the_number_of_pilots_conducted_what_is_the_number_of_pilots,
    states_pilot_purpose             = x3_4_does_the_article_state_the_purpose_of_the_pilot_s_that_have_been_conducted,
    procedure_decided_statement      = x3_5_does_the_article_state_how_the_overall_procedure_for_the_pilot_s_was_decided_upon,
    states_pilot_sample_size         = x3_6_does_the_article_state_the_sample_size_s_of_the_pilot_s_that_have_been_conducted,
    states_sample_size_justification = x3_6_1_if_the_article_state_the_pilot_s_sample_size_s_does_it_state_the_justification_of_the_sample_size_s,
    states_recruitment_method        = x3_7_does_the_article_state_the_recruitment_method_for_the_sample_in_the_pilot_studies,
    states_stopping_rule             = x3_8_does_the_article_state_the_stopping_rule_the_decision_behind_finalizing_piloting,
    stopping_rule_category           = x3_8_1_if_the_article_states_the_stopping_rule_is_it_possible_to_categorize_this_rule_into_one_or_more_of_the_categories_below,
    states_similarity_to_main        = x3_9_is_there_a_statement_on_how_similar_or_different_the_pilot_s_were_from_the_main_study_ies,
    states_pilot_data_avail          = x4_1_does_the_article_state_whether_or_not_data_from_the_pilot_s_are_available,
    pilot_data_statement             = x4_1_1_if_pilot_data_are_available_how_does_the_statement_indicate_that_the_data_are_available,
    pilot_data_accessible            = x4_1_2_if_pilot_data_are_available_can_you_access_download_and_open_the_data_files_without_an_additional_step_such_as_a_sign_up_or_a_login,
    states_pilot_code_avail          = x5_1_does_the_article_state_whether_or_not_pilot_analysis_scripts_are_available,
    pilot_code_statement             = x5_1_1_if_pilot_analyses_are_available_how_does_the_statement_indicate_that_they_are_available,
    pilot_code_accessible            = x5_1_2_if_pilot_analyses_are_available_can_you_access_download_and_open_the_pilot_analysis_scripts_without_an_additional_step_such_as_a_sign_up_or_a_login,
    states_pilot_materials_avail     = x6_1_does_the_article_state_whether_or_not_pilot_materials_methods_are_available,
    pilot_materials_statement        = x6_1_1_if_pilot_materials_methods_are_available_how_does_the_statement_indicate_that_they_are_available,
    pilot_materials_accessible       = x6_1_2_if_pilot_materials_methods_are_available_can_you_access_download_and_open_the_files_without_an_additional_step_such_as_a_sign_up_or_a_login,
    reports_pilot_results            = x7_1_does_the_article_report_results_or_outcomes_from_the_analysis_of_the_pilot_study_data,
    pilot_results_statement          = x7_1_1_if_pilot_results_or_outcomes_are_reported_what_are_the_reported_results,
    pilot_results_combined           = x7_1_2_does_the_article_state_that_the_data_or_results_from_the_pilot_were_combined_with_the_final_main_study_results,
    pilot_results_impact             = x7_1_3_does_the_article_state_whether_or_how_the_pilot_study_results_affected_the_main_study,
    any_other_details                = any_other_details,
    funding_manual                   = x8_1_does_the_article_include_a_funding_statement,
    coi_manual                       = x8_2_does_the_article_include_a_statement_indicating_whether_there_were_any_conflicts_of_interest,
    coi_statement_manual             = x8_2_1_if_there_is_a_conflict_of_interest_statement_what_is_the_statement,
    is_best_practice                 = is_the_pilot_reporting_in_this_article_an_example_of_best_practice_that_could_be_used_to_guide_others,
    coder_time                       = x9_2_how_much_time_did_it_take_you_to_code_this_article
  ) %>%
  mutate(doi = normalize_doi(doi_raw))

# [UPDATED] Explicit audit of test/NA removals and duplicate DOIs before deduplication
n_test_dropped <- sum(is.na(df_manual_pre$doi) | df_manual_pre$doi == "test" | coalesce(df_manual_pre$coder, "") == "test")
df_manual_valid <- df_manual_pre %>%
  filter(!is.na(doi), doi != "test", coalesce(coder, "") != "test")

dup_dois <- df_manual_valid %>% count(doi) %>% filter(n > 1)
if (nrow(dup_dois) > 0) {
  warning(sprintf("Found %d duplicate DOIs in manual coding; keeping first row per DOI.", nrow(dup_dois)))
}

df_manual <- df_manual_valid %>%
  distinct(doi, .keep_all = TRUE) %>%
  mutate(
    has_pilot_statement_clean = case_when(
      str_detect(coalesce(has_pilot_statement_raw, ""), regex("^yes", ignore_case = TRUE)) ~ "Yes",
      str_detect(coalesce(has_pilot_statement_raw, ""), regex("^no", ignore_case = TRUE))  ~ "No",
      TRUE ~ "Other"
    ),
    # Logical flag: TRUE strictly represents confirmed, author-conducted pilot reports
    has_pilot = (has_pilot_statement_clean == "Yes")
  )

cat("Manual screening cleaning completed:\n")
cat(sprintf(" - Test/invalid rows excluded:      %d\n", n_test_dropped))
cat(sprintf(" - Duplicate DOIs collapsed:        %d\n", nrow(dup_dois)))
cat(sprintf(" - Valid unique articles coded:     %d\n", nrow(df_manual)))
cat(sprintf(" - Confirmed pilot study reports:   %d (%.1f%%)\n", sum(df_manual$has_pilot), mean(df_manual$has_pilot) * 100))
cat(sprintf(" - Non-pilot articles:              %d (%.1f%%)\n\n", sum(!df_manual$has_pilot), mean(!df_manual$has_pilot) * 100))


# ==============================================================================
# 3. MERGING DATASETS (MANUAL + AUTOMATED PIPELINE METADATA)                ====
# ==============================================================================
cat("==============================================================================\n")
cat("STEP 3: MERGING MANUAL EXTRACTIONS WITH AUTOMATED PIPELINE METADATA\n")
cat("==============================================================================\n\n")

df_sample_clean <- raw_sample %>%
  mutate(doi = normalize_doi(doi)) %>%
  distinct(doi, .keep_all = TRUE)

df_index_clean <- raw_index %>%
  mutate(doi = normalize_doi(doi)) %>%
  distinct(doi, .keep_all = TRUE)

# [NEW] Join integrity checks
unmatched_sample <- nrow(anti_join(df_manual, df_sample_clean, by = "doi"))
unmatched_index  <- nrow(anti_join(df_manual, df_index_clean, by = "doi"))
if (unmatched_sample > 0 || unmatched_index > 0) {
  warning(sprintf("Unmatched manual DOIs -> sample: %d | index: %d", unmatched_sample, unmatched_index))
}

# Population frame: Full set of retrieved PDFs from 2022 Level 2 journals
df_full_frame <- df_index_clean %>%
  left_join(df_sample_clean, by = "doi") %>%
  left_join(
    df_manual %>% select(doi, coder, has_pilot, has_pilot_statement_clean,
                         false_positive_reason_raw, empirical_study_type_manual,
                         study_type_manual, n_studies_manual),
    by = "doi"
  )

# Analytical cohort: Screened keyword-hit articles joined with automated metadata
df_coded_merged <- df_manual %>%
  left_join(df_sample_clean, by = "doi") %>%
  left_join(df_index_clean %>% select(doi, research_area, keyword_hit, empirical), by = "doi")

# Create policy tiers for journal prestige (SJR) and openness policy (TOP Factor)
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

# Target sub-sample: Confirmed pilot reports (denominators for RQ2)
df_pilots <- df_coded_merged %>%
  filter(has_pilot == TRUE)

cat("Analytical cohorts established:\n")
cat(sprintf(" - Population sampling frame:  %d articles\n", nrow(df_full_frame)))
cat(sprintf(" - Manually screened cohort:   %d articles (Empirical='yes': %d)\n",
            nrow(df_coded_merged), sum(df_coded_merged$empirical == "yes", na.rm = TRUE)))
cat(sprintf(" - Confirmed pilot sub-cohort: %d articles (RQ2 Baseline)\n\n", nrow(df_pilots)))


# ==============================================================================
# 4. RQ1: PREVALENCE OF PILOT STUDY REPORTING                               ====
# ==============================================================================
cat("==============================================================================\n")
cat("STEP 4: RQ1 QUANTITATIVE PREVALENCE ESTIMATION & MODERATIONS\n")
cat("==============================================================================\n\n")

# --- 4.1 Sample-Level Confirmation Rate (Keyword Hits) ---
n_coded <- nrow(df_coded_merged)
n_pilots_found <- sum(df_coded_merged$has_pilot)
ci_coded <- binom::binom.confint(n_pilots_found, n_coded, method = "wilson")

cat("A. KEYWORD-HIT SCREEN CONFIRMATION RATE (Sample Level):\n")
cat(sprintf("   Confirmed Pilots: %d / %d\n", n_pilots_found, n_coded))
cat(sprintf("   Prevalence:       %.2f%% (95%% Wilson CI: [%.2f%%, %.2f%%])\n\n",
            ci_coded$mean * 100, ci_coded$lower * 100, ci_coded$upper * 100))

# --- 4.2 Population-Level Extrapolation across Retrieved Corpus ---
# [UPDATED] Compute database totals dynamically rather than hardcoding.
# Note: n_intext_hits (641) is obtained from the upstream metacheck/GROBID in-text
# parsing log (see automated_data_extraction/validation/match_pilot1_tei.R) across all
# 4,076 PDFs; pa_sample_index_pilot1.csv retains the raw Zotero keyword_hit flag (n = 1,030).
n_total_pdfs      <- nrow(df_full_frame)                                 # 4,076
n_empirical_frame <- sum(df_full_frame$empirical == "yes", na.rm = TRUE) # 3,856
n_intext_hits     <- 641  # Verified in-text hits across retrieved PDFs from upstream metacheck

hit_rate_all_pdfs  <- n_intext_hits / n_total_pdfs       # 15.73%
hit_rate_empirical <- n_intext_hits / n_empirical_frame  # 16.62% (upper bound if non-empirical hits exist)

# Note: Two-stage CIs scale the Stage-2 binomial CI by the Stage-1 hit rate
# (treating Stage-1 corpus counts on retrieved PDFs as fixed finite-population rates).
pop_est_all_mean  <- hit_rate_all_pdfs * ci_coded$mean
pop_est_all_lower <- hit_rate_all_pdfs * ci_coded$lower
pop_est_all_upper <- hit_rate_all_pdfs * ci_coded$upper

pop_est_emp_mean  <- hit_rate_empirical * ci_coded$mean
pop_est_emp_lower <- hit_rate_empirical * ci_coded$lower
pop_est_emp_upper <- hit_rate_empirical * ci_coded$upper

# [NEW] Store overall RQ1 prevalence metrics for CSV export
rq1_overall_summary <- tibble(
  Scope = c(
    "Keyword-Hit Sample Confirmation Rate",
    "Extrapolated Prevalence (All Retrieved PDFs)",
    "Extrapolated Prevalence (Empirical Articles Denominator)"
  ),
  Numerator_Count   = c(n_pilots_found, n_intext_hits, n_intext_hits),
  Denominator_Count = c(n_coded, n_total_pdfs, n_empirical_frame),
  Stage1_Hit_Rate   = c(NA_real_, hit_rate_all_pdfs, hit_rate_empirical),
  Stage2_Conf_Rate  = c(ci_coded$mean, ci_coded$mean, ci_coded$mean),
  Prevalence_Est    = c(ci_coded$mean, pop_est_all_mean, pop_est_emp_mean),
  CI_Lower_95       = c(ci_coded$lower, pop_est_all_lower, pop_est_emp_lower),
  CI_Upper_95       = c(ci_coded$upper, pop_est_all_upper, pop_est_emp_upper)
)

cat("B. POPULATION-LEVEL PREVALENCE ESTIMATE (2022 Level 2 Frame):\n")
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
# [UPDATED] Export both raw numeric CIs and formatted percentage strings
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

rq1_by_field        <- calc_subgroup_rq1(df_coded_merged, research_area)
rq1_by_country      <- calc_subgroup_rq1(df_coded_merged, first_author_country, min_n = 3)
rq1_by_registration <- calc_subgroup_rq1(df_coded_merged, registration_any)
rq1_by_funding      <- calc_subgroup_rq1(df_coded_merged, funding_category)
rq1_by_coi          <- calc_subgroup_rq1(df_coded_merged, coi_category)
rq1_by_sjr          <- calc_subgroup_rq1(df_coded_merged, sjr_tier)
rq1_by_top          <- calc_subgroup_rq1(df_coded_merged, top_tier)
rq1_by_grid         <- calc_subgroup_rq1(df_coded_merged, prestige_openness_grid)
# [UPDATED] Removed rq1_by_study_type here: empirical_study_type_manual is only coded
# for confirmed pilots (0 non-pilots coded); moved to Step 5.7 as conditional proportions.

cat("D. SUBGROUP PREVALENCE PREVIEWS:\n")
cat("1. By Research Area:\n")
print(as.data.frame(rq1_by_field))
cat("\n2. By Registration Status:\n")
print(as.data.frame(rq1_by_registration))
cat("\n3. By Conflict of Interest Statement Category:\n")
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
# 5. RQ2: QUANTITATIVE PILOT REPORTING PRACTICES                            ====
# ==============================================================================
cat("==============================================================================\n")
cat(sprintf("STEP 5: RQ2 METHODOLOGICAL REPORTING & OPEN SCIENCE PRACTICES (N = %d)\n", nrow(df_pilots)))
cat("==============================================================================\n\n")

n_p <- nrow(df_pilots)

# --- 5.1 Pilot Statement Length Metrics (Words & Characters) -------------------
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

# --- 5.2 Pilot Terminology Breakdown ------------------------------------------
# [UPDATED] Fixed regex bug: strip standard parenthetical form descriptions with fixed()
# before splitting on Google Forms multi-select delimiter ';'.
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

# --- 5.3 Methodological Reporting Transparency --------------------------------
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
    sum(is_substantive_text(df_pilots$states_pilot_purpose)),
    sum(is_substantive_text(df_pilots$procedure_decided_statement)),
    sum(is_substantive_text(df_pilots$states_pilot_sample_size)),
    sum(is_substantive_text(df_pilots$states_sample_size_justification)),
    sum(is_substantive_text(df_pilots$states_recruitment_method)),
    sum(is_substantive_text(df_pilots$states_stopping_rule) | is_substantive_text(df_pilots$stopping_rule_category)),
    sum(is_substantive_text(df_pilots$states_similarity_to_main))
  ),
  Total_Pilots = n_p
) %>%
  mutate(Disclosure_Rate = scales::percent(Disclosed_Count / Total_Pilots, accuracy = 0.1))

cat("C. METHODOLOGICAL DETAILS DISCLOSURE RATES:\n")
print(as.data.frame(method_details_tbl))
cat("\n")

# --- 5.4 Open Science Sharing Practices ---------------------------------------
# [UPDATED] Distinguish Any Affirmative Statement vs Publicly Declared (excl. 'not available' & 'upon request')
# vs Verified Login-Free Accessible, plus Sharing Method breakdown (Table 2).
open_science_tbl <- tibble(
  Artifact = c("Pilot Data", "Analysis Scripts/Code", "Materials & Methods"),
  Any_Statement_Yes = c(
    sum(is_affirmative(df_pilots$states_pilot_data_avail)),
    sum(is_affirmative(df_pilots$states_pilot_code_avail)),
    sum(is_affirmative(df_pilots$states_pilot_materials_avail))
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

# [NEW] Sharing method breakdown across artifacts (Table 2)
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
  df_pilots %>% filter(is_affirmative(states_pilot_data_avail)) %>%
    transmute(Artifact = "Pilot Data", Method = classify_sharing_method(pilot_data_statement)),
  df_pilots %>% filter(is_affirmative(states_pilot_code_avail)) %>%
    transmute(Artifact = "Analysis Scripts/Code", Method = classify_sharing_method(pilot_code_statement)),
  df_pilots %>% filter(is_affirmative(states_pilot_materials_avail)) %>%
    transmute(Artifact = "Materials & Methods", Method = classify_sharing_method(pilot_materials_statement))
) %>%
  count(Artifact, Method, sort = TRUE, name = "count") %>%
  mutate(percentage_of_all_pilots = scales::percent(count / n_p, accuracy = 0.1))

cat("D. OPEN SCIENCE ARTIFACT SHARING PRACTICES:\n")
print(as.data.frame(open_science_tbl))
cat("\n")

# --- 5.5 Results Disclosure & Integration with Main Study ---------------------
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

# --- 5.6 Composite Pilot Reporting Detail Score (0 - 8 scale) -----------------
# [UPDATED] Uses is_publicly_declared() for data/code/materials items
df_pilots <- df_pilots %>%
  mutate(
    score_purpose   = as.integer(is_substantive_text(states_pilot_purpose)),
    score_procedure = as.integer(is_substantive_text(procedure_decided_statement)),
    score_n         = as.integer(is_substantive_text(states_pilot_sample_size)),
    score_n_just    = as.integer(is_substantive_text(states_sample_size_justification)),
    score_stopping  = as.integer(is_substantive_text(states_stopping_rule) | is_substantive_text(stopping_rule_category)),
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
    Mean_Score   = mean(pilot_detail_score),
    SD_Score     = sd(pilot_detail_score),
    Median_Score = median(pilot_detail_score),
    IQR_Score    = IQR(pilot_detail_score),
    Min_Score    = min(pilot_detail_score),
    Max_Score    = max(pilot_detail_score)
  )

detail_score_frequencies <- df_pilots %>%
  count(pilot_detail_score, name = "count") %>%
  mutate(percentage = scales::percent(count / sum(count), accuracy = 0.1))

cat("F. COMPOSITE PILOT DETAIL SCORE SUMMARY (0 - 8 Scale):\n")
print(as.data.frame(detail_score_dist))
cat("\nScore Frequency Distribution:\n")
print(as.data.frame(detail_score_frequencies))
cat("\n")

# --- 5.7 [NEW] Empirical Study Designs & Coder Timing within Confirmed Pilots ---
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
# 6. EXPORT CLEAN ASSETS TO 'results/pilot_results/output/pilot1/'          ====
# ==============================================================================
cat("==============================================================================\n")
cat("STEP 6: EXPORTING CLEAN DATASETS AND TABLES TO OUTPUT FOLDER\n")
cat("==============================================================================\n\n")

# 1. Analytic Datasets
readr::write_csv(df_pilots,       file.path(dir_output, "pilot1_clean_rq1_rq2_pilots_only.csv"))
readr::write_csv(df_coded_merged, file.path(dir_output, "pilot1_clean_all_coded_articles.csv"))
readr::write_csv(df_full_frame,   file.path(dir_output, "pilot1_clean_full_sampling_frame.csv"))

# 2. RQ1 Prevalence Tables
readr::write_csv(rq1_overall_summary,        file.path(dir_output, "rq1_overall_prevalence_summary.csv"))
readr::write_csv(rq1_by_field,               file.path(dir_output, "rq1_summary_by_research_area.csv"))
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
readr::write_csv(coder_time_tbl,           file.path(dir_output, "pilot1_coder_duration_summary.csv"))

# 4. Computational Reproducibility Audit Log (safe sink)
sink(file.path(dir_output, "session_info_pilot1.txt"))
tryCatch({
  cat("==============================================================================\n")
  cat("PILOTING ASSESSMENT PROJECT: REPRODUCIBILITY AUDIT TRAIL\n")
  cat("Generated:", format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"), "\n")
  cat("System Locale:", Sys.getlocale(), "\n")
  cat("==============================================================================\n\n")
  print(sessionInfo())
}, finally = sink())

cat(sprintf("All quantitative analysis assets for Pilot 1 exported to '%s'.\n\n", dir_output))
cat("==============================================================================\n")
cat("PIPELINE EXECUTION COMPLETE FOR PILOT 1!\n")
cat("==============================================================================\n")