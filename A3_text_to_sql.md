# A3: Text-to-SQL. Three Part 1 questions, run on the data and compared with my own answers

Method: the AI (Claude) was given the schema and the question (v1), then the schema plus the metric definitions (v2). Each query was executed on the real data (loaded into SQLite with DATEDIFF supplied as a function, so the logic is tested but exact MySQL syntax is not). Results were compared with the reference answers from my own SQL and pandas work.

## Q6: 30-day readmissions (overall rate, then providers with 20+ admissions)
Reference: 313 readmissions of 9,551 admissions = 3.28%; top providers PRV54003 (12.5% on 24), PRV53366 (11.4% on 44), PRV56431 (10.7% on 28).

v1 (schema only) result: **wrong**. 381 readmissions of 1,200 admissions = 31.75%; top provider PRV56460 at 52.2% on 23.
Errors found:
1. Used `DATEDIFF(...) <= 30` with no lower bound, so overlapping stays (negative gaps) were counted as readmissions.
2. Kept only admissions that have a previous discharge (`prev_discharge IS NOT NULL`), so first admissions were dropped from the denominator (1,200 instead of 9,551).
3. No tie-break in the window ordering, so same-day admissions can be ordered inconsistently.
Fix to the prompt: add the definition "a readmission starts 0 to 30 days after the same patient's previous discharge; the rate divides by all admissions; first admissions are never readmissions; order by AdmissionDt then ClaimID".

v2 (schema + definitions) result: **correct**. 313 of 9,551 = 3.28%; provider ranking PRV54003 12.5%, PRV53366 11.4%, PRV56431 10.7%. Uses `COALESCE(gap_days BETWEEN 0 AND 30, 0)` over all admissions.

## Q4b: share of spend from the top 10% of patients
Reference: 6,397 patients = 72.7%.
v1 result: **correct** (NTILE(10) over patient totals gave 6,397 patients and 72.7%). No change needed.

## Q7a: providers that make 80% of spend
Reference: 256 providers (18.9%).
v1 result: **wrong by one**. It returned 255 because it filtered `running <= 0.8 * grand`, which leaves out the provider whose spend takes the running total past 80%.
Fix to the prompt: "count the providers needed to reach 80%, including the one that crosses the line".
v2 result: **correct**. `running - total < 0.8 * grand` returned 256.

## Summary
| Question | v1 | v2 |
|---|---|---|
| Q6 readmissions | Wrong (31.75% vs 3.28%) | Matches reference |
| Q4b top 10% share | Matches | (not needed) |
| Q7a 80% of spend | Wrong by one (255 vs 256) | Matches reference |
All three match the reference after the prompt fixes. The corrected SQL is in healthcare_queries.sql (Q6a/b, Q4b, Q7a).
