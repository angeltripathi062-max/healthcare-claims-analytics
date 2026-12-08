/*
UnitedHealthcare Medicare Claims — SQL Capstone
MySQL 8.0+
Purpose: reproduce the 10 business-question analyses and provider audit watchlist
described in the presentation.

BEFORE RUNNING
1) Create database healthcare_capstone.
2) Import the four source CSVs in MySQL Workbench as:
   beneficiarydata, inpatientdata, outpatientdata, provider
   Keep column names as in the source files.
3) Check that dates are DATE/DATETIME and reimbursement fields are numeric.
4) Run this script in MySQL Workbench.

Definitions follow the presentation:
- Claims = inpatient UNION ALL outpatient.
- Readmission = a new admission 0–30 days after the same patient's previous discharge.
- F1: outpatient claim starts strictly inside an inpatient stay.
- F2: inpatient admission overlaps the prior stay (negative gap).
- F3: reimbursed amount is zero.
- F4: provider average IP claim > 2x median provider average IP claim.
- F5: provider has >=20 admissions and readmission rate >2x overall.
- F6: attending physician bills through >=3 providers.
Flags are review indicators, not proof of fraud.
*/

CREATE DATABASE IF NOT EXISTS healthcare_capstone;
USE healthcare_capstone;

-- Normalize source table names to the names used below if necessary.
-- The imported tables must be named beneficiarydata, inpatientdata,
-- outpatientdata, and provider.

-- Shared claim set (temporary view for the analysis)
CREATE OR REPLACE VIEW all_claims AS
SELECT 'IP' AS ClaimType, BeneID, ClaimID, ClaimStartDt, ClaimEndDt,
       Provider, InscClaimAmtReimbursed AS Amt, AttendingPhysician,
       OperatingPhysician, OtherPhysician, DeductibleAmtPaid,
       AdmissionDt, DischargeDt, DiagnosisGroupCode,
       ClmAdmitDiagnosisCode
FROM inpatientdata
UNION ALL
SELECT 'OP' AS ClaimType, BeneID, ClaimID, ClaimStartDt, ClaimEndDt,
       Provider, InscClaimAmtReimbursed AS Amt, AttendingPhysician,
       OperatingPhysician, OtherPhysician, DeductibleAmtPaid,
       NULL AS AdmissionDt, NULL AS DischargeDt,
       NULL AS DiagnosisGroupCode, ClmAdmitDiagnosisCode
FROM outpatientdata;

CREATE OR REPLACE VIEW bene_cc AS
SELECT b.*,
       ((ChronicCond_Alzheimer=1)
       +(ChronicCond_Heartfailure=1)
       +(ChronicCond_KidneyDisease=1)
       +(ChronicCond_Cancer=1)
       +(ChronicCond_ObstrPulmonary=1)
       +(ChronicCond_Depression=1)
       +(ChronicCond_Diabetes=1)
       +(ChronicCond_IschemicHeart=1)
       +(ChronicCond_Osteoporasis=1)
       +(ChronicCond_rheumatoidarthritis=1)
       +(ChronicCond_stroke=1)) AS cc_count,
       TIMESTAMPDIFF(YEAR, STR_TO_DATE(DOB,'%Y-%m-%d'), '2009-12-31') AS age
FROM beneficiarydata b;

-- Q1: State demographics and chronic-condition burden
SELECT State, COUNT(*) AS patients, ROUND(AVG(age),1) AS avg_age,
       ROUND(100*AVG(Gender=2),1) AS pct_female,
       ROUND(100*AVG(RenalDiseaseIndicator='Y'),1) AS pct_renal,
       ROUND(100*AVG(cc_count>=4),1) AS pct_4plus_conditions,
       RANK() OVER (ORDER BY COUNT(*) DESC) AS state_rank
FROM bene_cc
GROUP BY State
ORDER BY patients DESC;

-- Q2a: Inpatient vs outpatient claim volume and spend
SELECT ClaimType, COUNT(*) AS claims, SUM(Amt) AS total_reimbursed,
       ROUND(AVG(Amt),2) AS avg_per_claim,
       ROUND(100*SUM(Amt)/SUM(SUM(Amt)) OVER (),1) AS pct_of_spend
FROM all_claims
GROUP BY ClaimType;

-- Q2b: Monthly claim count, reimbursement and month-over-month change
WITH monthly AS (
  SELECT DATE_FORMAT(ClaimStartDt,'%Y-%m') AS ym,
         COUNT(*) AS claims, SUM(Amt) AS reimbursed
  FROM all_claims
  WHERE ClaimStartDt >= '2009-01-01' AND ClaimStartDt < '2010-01-01'
  GROUP BY DATE_FORMAT(ClaimStartDt,'%Y-%m')
)
SELECT ym, claims, reimbursed,
       ROUND(100*(reimbursed-LAG(reimbursed) OVER (ORDER BY ym))
       / NULLIF(LAG(reimbursed) OVER (ORDER BY ym),0),1) AS mom_change_pct
FROM monthly ORDER BY ym;

-- Q3: Cost gap by chronic condition
WITH condition_long AS (
  SELECT BeneID,'Alzheimer' AS condition_name, ChronicCond_Alzheimer AS has_condition FROM bene_cc
  UNION ALL SELECT BeneID,'Heart failure',ChronicCond_Heartfailure FROM bene_cc
  UNION ALL SELECT BeneID,'Kidney disease',ChronicCond_KidneyDisease FROM bene_cc
  UNION ALL SELECT BeneID,'Cancer',ChronicCond_Cancer FROM bene_cc
  UNION ALL SELECT BeneID,'COPD',ChronicCond_ObstrPulmonary FROM bene_cc
  UNION ALL SELECT BeneID,'Depression',ChronicCond_Depression FROM bene_cc
  UNION ALL SELECT BeneID,'Diabetes',ChronicCond_Diabetes FROM bene_cc
  UNION ALL SELECT BeneID,'Ischemic heart disease',ChronicCond_IschemicHeart FROM bene_cc
  UNION ALL SELECT BeneID,'Osteoporosis',ChronicCond_Osteoporasis FROM bene_cc
  UNION ALL SELECT BeneID,'Rheumatoid arthritis',ChronicCond_rheumatoidarthritis FROM bene_cc
  UNION ALL SELECT BeneID,'Stroke',ChronicCond_stroke FROM bene_cc
),
patient_spend AS (
  SELECT BeneID,SUM(Amt) AS total_amt FROM all_claims GROUP BY BeneID
)
SELECT c.condition_name,
       SUM(c.has_condition=1) AS patients_with_condition,
       ROUND(100*AVG(c.has_condition=1),1) AS pct_patients,
       ROUND(AVG(CASE WHEN c.has_condition=1 THEN p.total_amt END),0) AS avg_with,
       ROUND(AVG(CASE WHEN c.has_condition=0 THEN p.total_amt END),0) AS avg_without,
       ROUND(AVG(CASE WHEN c.has_condition=1 THEN p.total_amt END)
            -AVG(CASE WHEN c.has_condition=0 THEN p.total_amt END),0) AS cost_gap
FROM condition_long c JOIN patient_spend p USING (BeneID)
GROUP BY c.condition_name ORDER BY cost_gap DESC;

-- Q4a: Reimbursement by chronic-condition-count band
WITH patient_spend AS (
  SELECT BeneID, SUM(Amt) AS total_amt, COUNT(*) AS claim_count
  FROM all_claims GROUP BY BeneID
)
SELECT CASE WHEN b.cc_count=0 THEN '0'
            WHEN b.cc_count<=2 THEN '1-2'
            WHEN b.cc_count<=4 THEN '3-4'
            WHEN b.cc_count<=6 THEN '5-6'
            ELSE '7+' END AS condition_band,
       COUNT(*) AS patients, ROUND(AVG(p.claim_count),1) AS avg_claims_per_patient,
       ROUND(AVG(p.total_amt),0) AS avg_reimbursed_per_patient
FROM patient_spend p JOIN bene_cc b USING (BeneID)
GROUP BY condition_band ORDER BY MIN(b.cc_count);

-- Q4b: Top decile patient share of total reimbursement
WITH patient_spend AS (
  SELECT BeneID,SUM(Amt) AS total_amt FROM all_claims GROUP BY BeneID
), ranked AS (
  SELECT *, NTILE(10) OVER (ORDER BY total_amt DESC) AS spend_decile
  FROM patient_spend
)
SELECT SUM(spend_decile=1) AS top_decile_patients,
       SUM(CASE WHEN spend_decile=1 THEN total_amt ELSE 0 END) AS top_decile_spend,
       SUM(total_amt) AS total_spend,
       ROUND(100*SUM(CASE WHEN spend_decile=1 THEN total_amt ELSE 0 END)
             /SUM(total_amt),1) AS top_decile_share_pct
FROM ranked;

-- Q5a: Top DRGs by admission count, LOS and cost per inpatient day
SELECT DiagnosisGroupCode AS drg, COUNT(*) AS admissions,
       ROUND(AVG(DATEDIFF(DischargeDt,AdmissionDt)),1) AS avg_los_days,
       ROUND(AVG(InscClaimAmtReimbursed),0) AS avg_reimbursed,
       ROUND(SUM(InscClaimAmtReimbursed)/
             SUM(GREATEST(DATEDIFF(DischargeDt,AdmissionDt),1)),0) AS cost_per_inpatient_day
FROM inpatientdata
GROUP BY DiagnosisGroupCode ORDER BY admissions DESC LIMIT 10;

-- Q5b: Reimbursement by length-of-stay band
SELECT CASE WHEN DATEDIFF(DischargeDt,AdmissionDt)=0 THEN '0 days'
            WHEN DATEDIFF(DischargeDt,AdmissionDt)<=3 THEN '1-3 days'
            WHEN DATEDIFF(DischargeDt,AdmissionDt)<=7 THEN '4-7 days'
            WHEN DATEDIFF(DischargeDt,AdmissionDt)<=14 THEN '8-14 days'
            ELSE '15+ days' END AS los_band,
       COUNT(*) AS admissions,
       ROUND(AVG(InscClaimAmtReimbursed),0) AS avg_reimbursed
FROM inpatientdata
GROUP BY los_band
ORDER BY MIN(DATEDIFF(DischargeDt,AdmissionDt));

-- Q6a/Q6b: 30-day readmissions overall and by provider
WITH ip_ordered AS (
  SELECT BeneID,Provider,ClaimID,AdmissionDt,DischargeDt,
         LAG(DischargeDt) OVER
           (PARTITION BY BeneID ORDER BY AdmissionDt,ClaimID) AS previous_discharge
  FROM inpatientdata
), ip_gap AS (
  SELECT *, DATEDIFF(AdmissionDt,previous_discharge) AS gap_days
  FROM ip_ordered
)
SELECT COUNT(*) AS admissions,
       SUM(gap_days BETWEEN 0 AND 30) AS readmissions,
       ROUND(100*SUM(gap_days BETWEEN 0 AND 30)/COUNT(*),2) AS readmission_rate_pct
FROM ip_gap;

WITH ip_ordered AS (
  SELECT BeneID,Provider,ClaimID,AdmissionDt,DischargeDt,
         LAG(DischargeDt) OVER
           (PARTITION BY BeneID ORDER BY AdmissionDt,ClaimID) AS previous_discharge
  FROM inpatientdata
), ip_gap AS (
  SELECT *,DATEDIFF(AdmissionDt,previous_discharge) AS gap_days FROM ip_ordered
)
SELECT Provider,COUNT(*) AS admissions,
       SUM(gap_days BETWEEN 0 AND 30) AS readmissions,
       ROUND(100*SUM(gap_days BETWEEN 0 AND 30)/COUNT(*),1) AS readmission_rate_pct
FROM ip_gap GROUP BY Provider HAVING COUNT(*)>=20
ORDER BY readmission_rate_pct DESC;

-- Q7a/Q7b: Provider concentration and top providers by spend
WITH p AS (
  SELECT Provider,SUM(Amt) AS amt FROM all_claims GROUP BY Provider
), r AS (
  SELECT Provider,amt,
         SUM(amt) OVER (ORDER BY amt DESC,Provider) AS running_spend,
         SUM(amt) OVER () AS total_spend
  FROM p
)
SELECT COUNT(*) AS providers_for_80pct,
       ROUND(100*COUNT(*)/(SELECT COUNT(*) FROM p),1) AS pct_of_providers
FROM r WHERE running_spend-amt < 0.8*total_spend;

SELECT Provider,COUNT(*) AS claims,COUNT(DISTINCT BeneID) AS unique_patients,
       COUNT(DISTINCT AttendingPhysician) AS unique_attending_physicians,
       ROUND(AVG(Amt),0) AS avg_claim,SUM(Amt) AS total_reimbursed,
       ROUND(100*SUM(Amt)/(SELECT SUM(Amt) FROM all_claims),2) AS pct_total_spend
FROM all_claims GROUP BY Provider ORDER BY total_reimbursed DESC LIMIT 10;

-- Q8a/Q8b: Physician network and same attending/operating physician
SELECT AttendingPhysician,COUNT(DISTINCT Provider) AS providers,
       COUNT(*) AS claims,SUM(Amt) AS total_reimbursed
FROM all_claims
WHERE AttendingPhysician IS NOT NULL AND AttendingPhysician<>'NA'
GROUP BY AttendingPhysician HAVING COUNT(DISTINCT Provider)>1
ORDER BY providers DESC,total_reimbursed DESC LIMIT 20;

SELECT ClaimType,COUNT(*) AS same_physician_claims,SUM(Amt) AS reimbursed,
       ROUND(100*COUNT(*)/
         (SELECT COUNT(*) FROM all_claims x WHERE x.ClaimType=a.ClaimType),2) AS pct_of_claim_type
FROM all_claims a
WHERE AttendingPhysician IS NOT NULL
  AND AttendingPhysician<>'NA'
  AND AttendingPhysician=OperatingPhysician
GROUP BY ClaimType;

-- Q9a/Q9b: Claim-level flags F1, F2, F3 and provider rollup
WITH ip_ordered AS (
  SELECT *,LAG(DischargeDt) OVER
    (PARTITION BY BeneID ORDER BY AdmissionDt,ClaimID) AS prev_discharge
  FROM inpatientdata
), flags AS (
  SELECT o.ClaimID,o.Provider,o.BeneID,o.InscClaimAmtReimbursed AS Amt,'F1' AS flag
  FROM outpatientdata o
  WHERE EXISTS (SELECT 1 FROM inpatientdata i
    WHERE i.BeneID=o.BeneID AND o.ClaimStartDt>i.AdmissionDt AND o.ClaimStartDt<i.DischargeDt)
  UNION ALL
  SELECT ClaimID,Provider,BeneID,InscClaimAmtReimbursed,'F2'
  FROM ip_ordered WHERE AdmissionDt<prev_discharge
  UNION ALL
  SELECT ClaimID,Provider,BeneID,InscClaimAmtReimbursed,'F3'
  FROM all_claims WHERE Amt=0
)
SELECT flag,COUNT(*) AS flagged_rows,SUM(Amt) AS reimbursement_on_flagged_rows
FROM flags GROUP BY flag;

WITH ip_ordered AS (
  SELECT *,LAG(DischargeDt) OVER
    (PARTITION BY BeneID ORDER BY AdmissionDt,ClaimID) AS prev_discharge
  FROM inpatientdata
), flags AS (
  SELECT o.ClaimID,o.Provider,o.BeneID,o.InscClaimAmtReimbursed AS Amt,'F1' AS flag
  FROM outpatientdata o
  WHERE EXISTS (SELECT 1 FROM inpatientdata i
    WHERE i.BeneID=o.BeneID AND o.ClaimStartDt>i.AdmissionDt AND o.ClaimStartDt<i.DischargeDt)
  UNION ALL
  SELECT ClaimID,Provider,BeneID,InscClaimAmtReimbursed,'F2'
  FROM ip_ordered WHERE AdmissionDt<prev_discharge
  UNION ALL
  SELECT ClaimID,Provider,BeneID,InscClaimAmtReimbursed,'F3'
  FROM all_claims WHERE Amt=0
)
SELECT Provider,COUNT(*) AS flagged_rows,
       SUM(flag='F1') AS f1_rows,SUM(flag='F2') AS f2_rows,
       SUM(flag='F3') AS f3_rows,SUM(Amt) AS amount_involved
FROM flags GROUP BY Provider
ORDER BY flagged_rows DESC,amount_involved DESC LIMIT 20;

-- Q10: Provider audit watchlist with F1-F6 and risk score
WITH
ip_ordered AS (
  SELECT *,LAG(DischargeDt) OVER
    (PARTITION BY BeneID ORDER BY AdmissionDt,ClaimID) AS prev_discharge
  FROM inpatientdata
),
f1 AS (
  SELECT DISTINCT o.Provider FROM outpatientdata o
  WHERE EXISTS (SELECT 1 FROM inpatientdata i
    WHERE i.BeneID=o.BeneID AND o.ClaimStartDt>i.AdmissionDt AND o.ClaimStartDt<i.DischargeDt)
),
f2 AS (SELECT DISTINCT Provider FROM ip_ordered WHERE AdmissionDt<prev_discharge),
f3 AS (SELECT DISTINCT Provider FROM all_claims WHERE Amt=0),
ip_avg AS (SELECT Provider,AVG(InscClaimAmtReimbursed) AS avg_ip_amt FROM inpatientdata GROUP BY Provider),
ip_rank AS (
  SELECT avg_ip_amt,ROW_NUMBER() OVER (ORDER BY avg_ip_amt) AS rn,COUNT(*) OVER () AS n
  FROM ip_avg
),
ip_median AS (
  SELECT AVG(avg_ip_amt) AS median_avg_ip FROM ip_rank
  WHERE rn IN (FLOOR((n+1)/2),CEIL((n+1)/2))
),
f4 AS (SELECT a.Provider FROM ip_avg a CROSS JOIN ip_median m WHERE a.avg_ip_amt>2*m.median_avg_ip),
ip_gap AS (
  SELECT Provider,BeneID,AdmissionDt,
         DATEDIFF(AdmissionDt,prev_discharge) AS gap_days
  FROM ip_ordered
),
overall_rate AS (
  SELECT AVG(gap_days BETWEEN 0 AND 30) AS rate FROM ip_gap
),
f5 AS (
  SELECT Provider FROM ip_gap GROUP BY Provider
  HAVING COUNT(*)>=20 AND AVG(gap_days BETWEEN 0 AND 30)>
    2*(SELECT rate FROM overall_rate)
),
physician_provider AS (
  SELECT AttendingPhysician,Provider FROM all_claims
  WHERE AttendingPhysician IS NOT NULL AND AttendingPhysician<>'NA'
  GROUP BY AttendingPhysician,Provider
),
f6 AS (
  SELECT DISTINCT Provider FROM physician_provider
  WHERE AttendingPhysician IN (
    SELECT AttendingPhysician FROM physician_provider
    GROUP BY AttendingPhysician HAVING COUNT(DISTINCT Provider)>=3
  )
),
spend AS (SELECT Provider,SUM(Amt) AS reimbursed FROM all_claims GROUP BY Provider),
scored AS (
  SELECT s.Provider,s.reimbursed,
    (f1.Provider IS NOT NULL)+(f2.Provider IS NOT NULL)+(f3.Provider IS NOT NULL)+
    (f4.Provider IS NOT NULL)+(f5.Provider IS NOT NULL)+(f6.Provider IS NOT NULL) AS risk_score,
    CONCAT_WS(',',IF(f1.Provider IS NOT NULL,'F1',NULL),
      IF(f2.Provider IS NOT NULL,'F2',NULL),IF(f3.Provider IS NOT NULL,'F3',NULL),
      IF(f4.Provider IS NOT NULL,'F4',NULL),IF(f5.Provider IS NOT NULL,'F5',NULL),
      IF(f6.Provider IS NOT NULL,'F6',NULL)) AS flags
  FROM spend s
  LEFT JOIN f1 ON s.Provider=f1.Provider
  LEFT JOIN f2 ON s.Provider=f2.Provider
  LEFT JOIN f3 ON s.Provider=f3.Provider
  LEFT JOIN f4 ON s.Provider=f4.Provider
  LEFT JOIN f5 ON s.Provider=f5.Provider
  LEFT JOIN f6 ON s.Provider=f6.Provider
)
SELECT Provider,reimbursed,risk_score,flags
FROM scored ORDER BY risk_score DESC,reimbursed DESC LIMIT 20;

-- VALIDATION CHECKS (run after source tables are imported)
-- Expected baseline from the presentation: 63,968 beneficiaries,
-- 9,551 inpatient claims, 125,841 outpatient claims, 135,392 total claims,
-- $132,861,240 reimbursed, and 1,353 providers.
SELECT 'beneficiarydata' AS source_table, COUNT(*) AS row_count FROM beneficiarydata
UNION ALL SELECT 'inpatientdata', COUNT(*) FROM inpatientdata
UNION ALL SELECT 'outpatientdata', COUNT(*) FROM outpatientdata
UNION ALL SELECT 'provider', COUNT(*) FROM provider;

SELECT ClaimType, COUNT(*) AS claims, SUM(Amt) AS reimbursed
FROM all_claims GROUP BY ClaimType;
SELECT COUNT(*) AS total_claims, SUM(Amt) AS total_reimbursed,
       COUNT(DISTINCT BeneID) AS patients, COUNT(DISTINCT Provider) AS providers
FROM all_claims;

-- Claims whose beneficiary or provider key does not exist in its lookup table.
SELECT COUNT(*) AS claims_without_beneficiary
FROM all_claims c LEFT JOIN beneficiarydata b ON c.BeneID=b.BeneID
WHERE b.BeneID IS NULL;
SELECT COUNT(*) AS claims_without_provider
FROM all_claims c LEFT JOIN provider p ON c.Provider=p.Provider
WHERE p.Provider IS NULL;

-- Duplicate key checks: expected zero for BeneID, ClaimID within each claim file,
-- and Provider. If ClaimID is not unique in the source, investigate before proceeding.
SELECT COUNT(*) AS duplicate_beneficiary_ids
FROM (SELECT BeneID FROM beneficiarydata GROUP BY BeneID HAVING COUNT(*)>1) d;
SELECT COUNT(*) AS duplicate_inpatient_claim_ids
FROM (SELECT ClaimID FROM inpatientdata GROUP BY ClaimID HAVING COUNT(*)>1) d;
SELECT COUNT(*) AS duplicate_outpatient_claim_ids
FROM (SELECT ClaimID FROM outpatientdata GROUP BY ClaimID HAVING COUNT(*)>1) d;
SELECT COUNT(*) AS duplicate_provider_ids
FROM (SELECT Provider FROM provider GROUP BY Provider HAVING COUNT(*)>1) d;
