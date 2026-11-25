# Codebook: Manually Coded Variables (Main Study)

*Piloting Assessment in Psychology: Registered Report Stage 1*  
*Repository path: analysis/quantitative/codebook.md*

This codebook defines the 23 core conceptual variables (captured across 28 fields including conditional items) manually extracted from empirical articles reporting pilot studies. It maps each item from the Main Study Coding Form to its corresponding column name in the analytical R pipeline and exported datasets (`df_pilots`, `df_coded_merged`).

---

## 1. Variable Dictionary

| Variable Category & Item | Pipeline Variable Name | Format / Type & Response Options | Operational Definition & Extraction Rules |
| :--- | :--- | :--- | :--- |
| **Main study information** | | | |
| Count of study(ies) `[2.3]` | `n_studies_manual` | **Numeric (Integer)**<br>`1`, `2`, `3`, … | Total count of distinct *main* empirical studies reported (excluding pilot studies). Subdivided studies (e.g., Study 1a, 1b) are counted separately. |
| Type of study(ies) `[2.4]` | `study_type_manual` | **Single-choice**<br>• Empirical study*<br>• Non-empirical study<br>• Other* | Broad study category. Selecting `Empirical study*` triggers item 2.4.1. |
| Type of empirical study `[2.4.1]` | `empirical_study_type_manual` | **Multiple-choice** *(if empirical)*<br>• Experimental study<br>• Quantitative observational study<br>• Qualitative study<br>• Randomized Controlled Trial (RCT)<br>• Meta-analysis or review<br>• Simulation study<br>• Other (please specify) | Design(s) utilized across reported main studies. Multiple selections are semicolon-separated (`;`). Analyzed conditionally within confirmed pilots. |
| **Pilot study reporting** | | | |
| Pilot statement `[3.1]` | `pilot_statement_text` | **Open text (Verbatim)**<br>Verbatim string(s) | Verbatim sentence(s) stating or describing the pilot study. Multiple distinct or disjoint mentions are separated by a double semicolon (` ;; `). |
| Terminology `[3.2]` | `pilot_term_used` | **Multiple-choice**<br>• “Pilot*” (study, trial, test, etc.)<br>• “Preliminary” (study, test, etc.)<br>• “Feasibility” (study, trial, etc.)<br>• Other* | Specific lexical terms used by authors to designate preliminary investigations. |
| Number `[3.3]` | `states_n_pilots` | **Single-choice**<br>• Yes / No / Other* | Discloses whether the manuscript explicitly states the total number/volume of pilot studies conducted. |
| *Number statement `[3.3.1]` | `n_pilots_stated` | **Single-choice** *(if 3.3 = Yes)*<br>• One pilot study reported (single study)<br>• One pilot study per each main study reported (multiple studies)<br>• Multiple pilot studies per each main study reported<br>• Other* | Structural deployment of pilot studies relative to main studies. |
| Purpose `[3.4]` | `states_pilot_purpose` | **Single-choice**<br>• Yes / No / Other* | Discloses whether the manuscript states the explicit rationale or goal of running the pilot. Credited in Detail Score. |
| *Purpose statement `[3.4.1]` | `pilot_purpose_statement` | **Open text (Verbatim)** *(if 3.4 = Yes)*<br>Verbatim string | Exact sentence(s) stating the pilot's purpose (e.g., stimuli validation, parameter calibration, feasibility check). |
| Stopping rule `[3.5]` | `states_stopping_rule` | **Single-choice**<br>• Yes / No / Other* | Discloses the decision rule or threshold for concluding piloting. Credited for any documented rationale. Credited in Detail Score. |
| *Stopping rule statement `[3.5.1]` | `stopping_rule_statement` | **Open text (Verbatim)** *(if 3.5 = Yes)*<br>Verbatim string | Verbatim description of when or why pilot data collection was terminated. |
| *Stopping rule category `[3.5.2]` | `stopping_rule_category` | **Multiple-choice** *(if 3.5 = Yes)*<br>• Method working<br>• Findings as expected<br>• Predetermined sample size<br>• Issues resolved<br>• Participants understand<br>• Resources<br>• Other* | Category classification of the stopping decision. Multiple selections permitted. |
| Procedure `[3.6]` | `states_how_procedure_decided` | **Single-choice**<br>• Yes / No / Other* | Discloses procedural provenance (how the pilot workflow, tasks, or measures were decided upon). Credited in Detail Score. |
| *Procedure statement `[3.6.1]` | `procedure_decided_statement` | **Open text (Verbatim)** *(if 3.6 = Yes)*<br>Verbatim string | Verbatim statement detailing the procedural origin or decision rationale. |
| Sample size `[3.7]` | `states_pilot_sample_size` | **Single-choice**<br>• Yes / No / Other* | Discloses explicit pilot sample size (*N* participants, trials, stimuli). Credited in Detail Score. |
| *Sample size statement `[3.7.1]` | `pilot_sample_size_statement` | **Open text (Verbatim)** *(if 3.7 = Yes)*<br>Verbatim string | Verbatim statement reporting the pilot sample size. |
| *Sample size justification `[3.7.2]` | `states_sample_size_justification` | **Open text (Verbatim)** *(if 3.7 = Yes)*<br>Verbatim string (blank if absent) | Documented rationale for pilot sample size (power calculations, resource constraints, standard heuristics). Credited in Detail Score. |
| Recruitment method `[3.8]` | `states_recruitment_method` | **Single-choice**<br>• Yes / No / Other* | Discloses participant recruitment/sampling method for the pilot (e.g., student pool, Prolific, clinical cohort). |
| *Recruitment method statement `[3.8.1]` | `recruitment_method_statement` | **Open text (Verbatim)** *(if 3.8 = Yes)*<br>Verbatim string | Verbatim statement describing the recruitment pipeline. |
| Pilot similarity `[3.9]` | `states_similarity_to_main` | **Single-choice**<br>• Yes / No / Other* | Discloses explicit comparisons regarding similarity or divergence between pilot and main study. |
| *Pilot similarity statement `[3.9.1]` | `similarity_to_main_statement` | **Open text (Verbatim)** *(if 3.9 = Yes)*<br>Verbatim string | Verbatim comparison statement. Marked `[Uncertain]` if ambiguous or inferred. |
| **Pilot data sharing** | | | |
| Data availability `[4.1]` | `states_pilot_data_avail` | **Single-choice**<br>• Yes<br>• No (skip to next section)<br>• Other* | Declaration of pilot data availability. Public sharing (excluding "upon request" and negations) credited in Detail Score. |
| *Data sharing method `[4.1.1]` | `pilot_data_statement` | **Multiple-choice** *(if 4.1 = Yes)*<br>• Upon request from the authors<br>• Personal or institution website<br>• Online repository (OSF, GitHub, FigShare, etc.)<br>• Journal supplementary materials / appendix<br>• Available from a third party<br>• Other* | Declared hosting mechanism for pilot data. |
| *Data accessibility `[4.1.2]` | `pilot_data_accessible` | **Single-choice** *(if 4.1 = Yes)*<br>• Yes / No / Other* | Direct, login-free accessibility: coder verified that data files can be downloaded without registration, account creation, or barrier. |
| **Pilot analysis script sharing** | | | |
| Analysis script availability `[5.1]` | `states_pilot_code_avail` | **Single-choice**<br>• Yes<br>• No (skip to next section)<br>• Other* | Declaration of pilot analysis code/script availability. Public sharing credited in Detail Score. |
| *Analysis script sharing method `[5.1.1]` | `pilot_code_statement` | **Multiple-choice** *(if 5.1 = Yes)*<br>(Same options as 4.1.1) | Declared hosting mechanism for pilot code. |
| *Analysis script accessibility `[5.1.2]` | `pilot_code_accessible` | **Single-choice** *(if 5.1 = Yes)*<br>• Yes / No / Other* | Direct, login-free verification of script files. |
| **Pilot methods and materials sharing** | | | |
| Materials availability `[6.1]` | `states_pilot_materials_avail` | **Single-choice**<br>• Yes<br>• No (skip to next section)<br>• Other* | Declaration of pilot materials/stimuli availability. Public sharing credited in Detail Score. |
| *Materials sharing method `[6.1.1]` | `pilot_materials_statement` | **Multiple-choice** *(if 6.1 = Yes)*<br>(Same options as 4.1.1) | Declared hosting mechanism for pilot materials. |
| *Materials accessibility `[6.1.2]` | `pilot_materials_accessible` | **Single-choice** *(if 6.1 = Yes)*<br>• Yes / No / Other* | Direct, login-free verification of materials files. |
| **Pilot results & integration** | | | |
| Pilot results statement `[7.1]` | `reports_pilot_results` | **Single-choice**<br>• Yes / No / Other* | Discloses whether quantitative or qualitative findings from the pilot data are reported. Credited in Detail Score. |
| *Pilot results report `[7.1.1]` | `pilot_results_statement` | **Open text (Verbatim)** *(if 7.1 = Yes)*<br>Verbatim string | Verbatim statistical outcomes, descriptive estimates, or qualitative observations from the pilot. |
| *Pilot results use `[7.1.2]` | `pilot_results_combined` | **Single-choice** *(if 7.1 = Yes)*<br>• Yes, both data and results combined into main sample<br>• Yes, only the results combined/used<br>• No, stated not combined with main study sample<br>• No, no statement about combining<br>• Other* | Documents whether pilot data or participants were pooled into the final inferential analyses of the main study. |
| Pilot results impact `[7.1.3]` | `pilot_results_impact` | **Open text (Verbatim)**<br>Verbatim string (blank if absent) | Discloses whether and how pilot results influenced the main study (e.g., item pruning, stimulus adjustment, trial timing). |
| Other details | `any_other_details` | **Open text**<br>Free text | Field for capturing unique, unclassified pilot reporting practices or coding ambiguities. |
| **Additional information** | | | |
| Exemplary reporting | `is_best_practice` | **Single-choice**<br>• Yes / No / Other* | Coder flag identifying articles demonstrating transparent, comprehensive reporting suitable as a field best-practice model. |

*Notes.* Asterisk (\*) indicates options that prompt a conditional free-text field for specification.
