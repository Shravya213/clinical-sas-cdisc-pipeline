/*Project:      End-to-End Clinical SAS Pipeline (Raw -> SDTM -> ADaM -> TLF)
Purpose:      Demonstrate CDISC-aligned data mapping, analysis dataset derivation, and regulatory-style TLF generation using simulated clinical trial data.
Author:       Shravya, M.Pharm (Pharmacology)
Tools:        Base SAS, CDISC SDTM/ADaM Principles, PROC REPORT, ODS RTF
Run Note:     Update the output path in %let outpath= before running locally or in SAS OnDemand for Academics.*/

%let studyid = ST01;
%let outpath = .;  /* Replace '.' with your folder path, e.g., /home/uXXXX/out */

/*=============================================================================
  1. CREATE SIMULATED RAW CLINIC DATASETS
=============================================================================*/
data raw_dm;
    length site_code $3 patient_no $3 gender $6 arm_desc $10 took_dose $3;
    input site_code $ patient_no $ age_yrs gender $ arm_desc $ took_dose $ first_dose_dt :yymmdd10.;
    format first_dose_dt yymmdd10.;
    datalines;
S01 101 28 Female Drug_A Yes 2026-11-30
S01 102 45 Male   Placebo Yes 2026-12-01
S02 103 34 Female Drug_A No  .
S02 104 52 Male   Drug_A Yes 2026-11-29
S02 105 39 Female Placebo Yes 2026-12-02
S03 106 61 Male   Drug_A Yes 2026-11-28
;
run;

data raw_ae;
    length site_code $3 patient_no $3 verbatim_term $30 preferred_term $20
           severity $8 serious_flag $3;
    input site_code $ patient_no $ start_date :yymmdd10. severity $ serious_flag $
          verbatim_term $ preferred_term $;
    format start_date yymmdd10.;
    datalines;
S01 101 2026-12-01 MODERATE No  Pounding_headache        Headache
S01 101 2026-12-04 MILD     No  Mild_headache_again      Headache
S01 101 2026-11-25 MILD     No  Felt_sick_to_stomach     Nausea
S01 102 2026-12-02 SEVERE   Yes Widespread_skin_rash     Rash
S02 104 2026-12-01 MILD     No  Slight_dizziness         Dizziness
S03 106 2026-12-03 MODERATE No  Felt_very_dizzy          Dizziness
;
run;

/*=============================================================================
  2. SDTM MAPPING: DM (Demographics) & AE (Adverse Events)
=============================================================================*/
data sdtm_dm;
    length STUDYID $4 DOMAIN $2 USUBJID $15 SUBJID $3 SITEID $3
           AGEU $5 SEX $1 ARM $10;
    set raw_dm;

    STUDYID = "&studyid";
    DOMAIN  = 'DM';
    SITEID  = site_code;
    SUBJID  = patient_no;
    USUBJID = catx('-', STUDYID, SITEID, SUBJID);

    AGE  = age_yrs;
    AGEU = 'YEARS';

    if upcase(gender) = 'FEMALE' then SEX = 'F';
    else if upcase(gender) = 'MALE' then SEX = 'M';

    ARM = tranwrd(arm_desc, '_', ' ');

    /* Keep standardized SDTM columns plus helper fields for demo ADSL step */
    keep STUDYID DOMAIN USUBJID SUBJID SITEID AGE AGEU SEX ARM took_dose first_dose_dt;
run;

proc sort data=raw_ae;
    by site_code patient_no start_date;
run;

data sdtm_ae;
    length STUDYID $4 DOMAIN $2 USUBJID $15 AETERM $30 AEDECOD $20
           AESEV $8 AESER $1 AESTDTC $10;
    set raw_ae;
    by site_code patient_no start_date;

    STUDYID = "&studyid";
    DOMAIN  = 'AE';
    USUBJID = catx('-', STUDYID, site_code, patient_no);

    /* Sequence number per subject */
    if first.patient_no then AESEQ = 1;
    else AESEQ + 1;

    AETERM  = tranwrd(verbatim_term, '_', ' ');
    AEDECOD = preferred_term;
    AESEV   = severity;

    if upcase(serious_flag) = 'YES' then AESER = 'Y';
    else AESER = 'N';

    /* ISO 8601 character date */
    AESTDTC = put(start_date, yymmdd10.);

    keep STUDYID DOMAIN USUBJID AESEQ AETERM AEDECOD AESEV AESER AESTDTC;
run;

/*=============================================================================
  3. ADaM DERIVATIONS: ADSL (Subject-Level) & ADAE (Adverse Events)
=============================================================================*/
data adam_adsl;
    length AGEGR1 $12 TRT01P $10 SAFFL $1;
    set sdtm_dm;

    if not missing(AGE) then do;
        if AGE < 40 then AGEGR1 = '<40 years';
        else AGEGR1 = '>=40 years';
    end;

    TRT01P = ARM;
    if TRT01P = 'Drug A' then TRT01PN = 1;
    else if TRT01P = 'Placebo' then TRT01PN = 2;

    if took_dose = 'Yes' then SAFFL = 'Y';
    else SAFFL = 'N';

    TRTSDT = first_dose_dt;
    format TRTSDT yymmdd10.;

    drop took_dose first_dose_dt;
run;

proc sort data=sdtm_ae;   by USUBJID; run;
proc sort data=adam_adsl; by USUBJID; run;

data adam_adae;
    length TRTEMFL $1;
    merge sdtm_ae(in=a)
          adam_adsl(keep=USUBJID TRT01P TRT01PN SAFFL TRTSDT);
    by USUBJID;
    if a;

    /* Convert ISO 8601 text date to numeric SAS date for math */
    ASTDT = input(AESTDTC, yymmdd10.);
    format ASTDT yymmdd10.;

    /* Treatment-Emergent Flag (started on or after first dose) */
    if SAFFL = 'Y' and not missing(ASTDT) and not missing(TRTSDT) and ASTDT >= TRTSDT
        then TRTEMFL = 'Y';
    else TRTEMFL = 'N';
run;

/*=============================================================================
  4. TLFs: TABLE 14.1.1 (DEMOGRAPHICS) & TEAE UNIQUE-PATIENT COUNTS
=============================================================================*/
proc means data=adam_adsl noprint;
    where SAFFL = 'Y';
    class TRT01PN TRT01P;
    var AGE;
    output out=age_stats (where=(_TYPE_=3))
           n=n_val mean=mean_val std=std_val min=min_val max=max_val;
run;

/* Remove duplicate (USUBJID, AEDECOD) pairs to count UNIQUE patients */
proc sort data=adam_adae out=ae_unique nodupkey;
    where TRTEMFL = 'Y';
    by USUBJID TRT01PN TRT01P AEDECOD;
run;

proc freq data=ae_unique noprint;
    tables TRT01PN * TRT01P * AEDECOD / out=teae_counts;
run;

/* Export regulatory-style Word/RTF tables */
ods rtf file="&outpath./table_14_1_1_demographics.rtf" style=journal;

title1 "Table 14.1.1: Summary of Age (Years) - Safety Population";
footnote1 "Source: ADaM ADSL | Program: end_to_end_pipeline.sas";

proc report data=age_stats nowd;
    column TRT01PN TRT01P n_val mean_val std_val min_val max_val;
    define TRT01PN  / order noprint;
    define TRT01P   / display "Treatment Arm";
    define n_val    / display "N"    format=4.;
    define mean_val / display "Mean" format=6.1;
    define std_val  / display "SD"   format=6.2;
    define min_val  / display "Min"  format=4.;
    define max_val  / display "Max"  format=4.;
run;

title1 "Table 14.3.1: Unique Patients with Treatment-Emergent Adverse Events";
footnote1 "Source: ADaM ADAE (TRTEMFL = 'Y', deduplicated by USUBJID & AEDECOD)";

proc report data=teae_counts nowd;
    column TRT01PN TRT01P AEDECOD COUNT;
    define TRT01PN / order noprint;
    define TRT01P  / order "Treatment Arm";
    define AEDECOD / display "Preferred Term (AEDECOD)";
    define COUNT   / display "Unique Patients (n)" format=4.;
run;

ods rtf close;
title; footnote;

/*=============================================================================
  5. QUICK DATA CHECK USING PROC SQL (LEFT JOIN: KEEP PATIENTS WITH NO AE)
=============================================================================*/
proc sql;
    create table qc_dm_ae_overview as
    select a.USUBJID,
           a.TRT01P,
           a.SAFFL,
           b.AEDECOD,
           b.TRTEMFL
    from adam_adsl as a
    left join adam_adae as b
        on a.USUBJID = b.USUBJID
    order by a.USUBJID;
quit;
