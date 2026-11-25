# Quantitative Analysis Pipelines: Pilot 1 and Pilot 2

*Ettore Ambrosini, University of Padova, November 2026.*  
*LLM transparency: this README was drafted with Gemini 3.8 Flash and reviewed by Ettore Ambrosini.*

This folder contains the complete R analysis pipelines, auxiliary metadata inputs, and reproducibility documentation for the quantitative analyses of **Pilot 1 (2022)** and **Pilot 2 (2023)**. These scripts estimate pilot study prevalence and subgroup moderations (RQ1), audit methodological reporting and open-science practices (RQ2), and compute the Composite Pilot Reporting Detail Score.

Detailed summary tables and full interpretations are reported in Supplement 2 (`results/pilot_results/pa_results_pilot1_pilot2.pdf`).

---

### Directory Contents

| Path | Description |
|---|---|
| `pa_quant_RQ1_2_pilot1.R` | Complete data cleaning, merging, and quantitative analysis pipeline for Pilot 1 (*N* = 162 screened articles, *n* = 65 confirmed pilots). |
| `pa_quant_RQ1_2_pilot2.R` | Complete data cleaning, merging, and quantitative analysis pipeline for Pilot 2 (*N* = 185 screened articles, *n* = 84 confirmed pilots). |
| `input_data/` | Upstream metadata (`pa_sample_pilot1.csv`, `pa_sample_pilot2.csv`) and sampling-frame indices (`pa_sample_index_pilot1.csv`, `pa_sample_index_pilot2.csv`) merged with manual coding files. |

---

### How to Run

Both scripts automatically detect the repository root directory (`pilot-assessment/`), meaning they can be executed either from within RStudio or directly from the terminal.

#### 1. Input Sources
The pipelines ingest:
1. Raw manual coding forms located in `manual_data_extraction/data/` (`pa_coding_form_raw_data_pilot1.csv` and `pa_coding_form_raw_data_pilot2.csv`).
2. Automated metadata and index files located in `analysis/quantitative/input_data/`.

#### 2. Terminal Execution
From the root of the repository (`pilot-assessment/`), run:

```bash
Rscript analysis/quantitative/pa_quant_RQ1_2_pilot1.R
Rscript analysis/quantitative/pa_quant_RQ1_2_pilot2.R
```

#### 3. Outputs
All generated analytic datasets, summary CSV tables (`rq1_*` and `rq2_*`), and computational audit logs are written directly to:
- `results/pilot_results/pilot1/`
- `results/pilot_results/pilot2/`

---

### Computational Requirements

- **R version:** ≥ 4.4.0
- **Required CRAN packages:** `tidyverse`, `janitor`, `scales`, `binom`
- *Note:* In accordance with open-science computational standards, these scripts do not automatically modify your local library. If any required package is missing, execution halts with an informative message.
- Exact session information, OS environment, and package versions are logged upon completion in `results/pilot_results/pilot1/session_info_pilot1.txt` and `results/pilot_results/pilot2/session_info_pilot2.txt`.

---

### License

All code and data assets are licensed under **CC BY 4.0**; see [`../../LICENSE`](../../LICENSE).