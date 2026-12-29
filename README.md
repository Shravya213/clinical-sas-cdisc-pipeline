# End-to-End Clinical SAS Pipeline (Raw → SDTM → ADaM → TLF)

A self-directed Clinical SAS programming portfolio project demonstrating core
CDISC-aligned data standardization, analysis dataset derivations, and
regulatory-style safety/demographics reporting using simulated trial data.

## Project Workflow
1. **Raw Data Creation:** Simulated clinic Demographics (`raw_dm`) and Adverse Events (`raw_ae`) datasets.
2. **SDTM Mapping (`DM`, `AE`):**
   - Constructed unique subject identifiers (`USUBJID`) using `catx()`.
   - Assigned subject-level `AESEQ` with `BY`-group `FIRST.` processing.
   - Standardized controlled terminology (`SEX`, `AESER`) and converted dates to ISO 8601 character format (`AESTDTC`).
3. **ADaM Derivations (`ADSL`, `ADAE`):**
   - Derived `AGEGR1`, `TRT01P`/`TRT01PN`, and Safety Population Flag (`SAFFL`).
   - Executed one-to-many `MERGE` (`in=a` / `if a;`), converted `AESTDTC` to numeric `ASTDT` (`input()` + `format`), and derived Treatment-Emergent flag (`TRTEMFL`).
4. **TLFs & QC:**
   - Generated Word-compatible RTF tables (`table_14_1_1_demographics.rtf`) via `PROC REPORT` and `ODS RTF` (`style=journal`).
   - Counted unique patients per TEAE using `PROC SORT nodupkey` + `PROC FREQ`.
   - Verified subject-level coverage using `PROC SQL LEFT JOIN`.

## How to Run
Open `end_to_end_pipeline.sas` in **SAS OnDemand for Academics** (or Base SAS), update the `%let outpath=` macro variable to your preferred output folder, and run the script.

## Sample Output Tables (Generated in SAS OnDemand for Academics)
<img width="1271" height="407" alt="sample_tlf_tables png" src="https://github.com/user-attachments/assets/f9c39485-2a48-46a9-9139-b80df49d05c8" />

## Outputs
Generated regulatory-style summary outputs (`Table 14.1.1` – Summary of Age, `Table 14.3.1` – Unique Patients with TEAEs) are uploaded directly in this repository.

## Author
**Shravya** — M.Pharm (Pharmacology), 2026 | Aspiring Clinical SAS Programmer / Clinical Data Associate
