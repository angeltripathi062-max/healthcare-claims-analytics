# AI reflection note

**Where AI helped.** It turned one-line provider summaries into readable audit briefs, explained ICD-9 and DRG codes in plain English, and produced working SQL for window-function questions. In the SQL test, one of three first-draft queries (Q4b) was already right, and all three matched the reference after the prompt was improved.

**Where AI got things wrong.** A zero-shot brief (v1) used an outside readmission benchmark of 15 to 20% that does not fit this dataset (overall rate 3.28%), which made a 10.0% rate look low and a 25.0% rate on only 4 admissions look alarming; it also used strong wording such as "suspicious billing patterns" and rated a control provider High. The first-draft SQL for Q6 gave a readmission rate of 31.75% instead of 3.28%, because it counted overlapping stays as readmissions and dropped first admissions from the denominator; Q7a was off by one provider (255 vs 256). Every number was checked against the SQL and Python results. Supplying benchmarks, rules and metric definitions removed these errors.

**Why a flagged provider must never be called fraudulent without an audit.** The flags are rules applied to claim data. They show a pattern, not intent. Zero-amount claims can be denials, overlapping stays can be transfers recorded as two stays, and a high readmission rate on few admissions can be chance (PRV52569 has 30 admissions; PRV53639's 25% is 1 in 4). The data has no fraud label and no billed amount. A flag decides who is reviewed first; a human auditor must request the records and decide.

**Data rule followed.** Only provider-level summaries and aggregated tables were given to the AI. No BeneIDs, patient rows or dates of birth.
