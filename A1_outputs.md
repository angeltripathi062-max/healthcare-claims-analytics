# A1 outputs: audit briefs for five providers, three prompt versions
Run with Claude (the prompts are in prompts_A1_provider_brief.md). Only provider-level numbers were used. Check section at the end.

Source rows (provider_summary.csv): PRV52569 56 claims, $233,460, avg $4,169, 30 admissions, readmission 10.0%, score 4 (F1,F2,F3,F5) | PRV53866 859 claims, $6,097,440, avg $7,098, 604 admissions, 3.6%, score 3 (F1,F2,F3) | PRV56460 248 claims, $1,734,740, avg $6,995, 154 admissions, 7.1%, score 3 (F2,F3,F5) | PRV57035 (control) 113 claims, $175,530, avg $1,553, 15 admissions, 0.0%, score 0 | PRV53639 (control) 97 claims, $46,640, avg $481, 4 admissions, 25.0%, score 0.

## v1 (zero-shot: provider row only)
**PRV52569.** Risk level: High. This provider has four flags (F1, F2, F3, F5) on only 56 claims, which suggests suspicious billing patterns. The 10.0% readmission rate is below typical national Medicare readmission rates of roughly 15 to 20%, but the combination of flags is unusual. Recommend a full claims audit and review of physician billing.
**PRV53866.** Risk level: High. $6.1 million across 859 claims with three flags (F1, F2, F3). The average claim of $7,098 is large for a provider with 767 patients. Recommend auditing inpatient claims for duplicate or overlapping billing.
**PRV56460.** Risk level: High. Three flags (F2, F3, F5) and a 7.1% readmission rate on 154 admissions. Readmissions are below typical Medicare levels (about 15 to 20%), so the readmission flag may be an artefact. Overlapping stays and zero-amount claims should be reviewed.
**PRV57035.** Risk level: Low. No flags, 0.0% readmissions, average claim $1,553. No action needed beyond routine monitoring.
**PRV53639.** Risk level: High. Readmission rate of 25.0% is well above typical Medicare rates of 15 to 20%, suggesting quality-of-care or billing concerns. Recommend review.

## v2 (role + context: flag rules and benchmarks, median avg IP claim $9,327, overall readmission 3.28%)
**PRV52569.** Four flags (F1, F2, F3, F5). Readmission 10.0% is about 3.0 times the 3.28% portfolio rate and above the 6.55% F5 threshold (30 admissions). Average claim $4,169 is below the $9,327 median, so F4 does not apply. The row gives flags but no claim counts, so the size of F1 to F3 cannot be judged. Review is warranted; the data does not show intent.
**PRV53866.** Three flags (F1, F2, F3). Readmission 3.6% is close to the 3.28% benchmark, so no F5. Average claim $7,098 is below the median. The main reason to review is size: $6,097,440 on 859 claims and 604 admissions. Flag counts are not given, so one or two flagged claims would be a weak signal.
**PRV56460.** Three flags (F2, F3, F5). Readmission 7.1% is just above the 6.55% threshold on 154 admissions, so F5 is marginal. Average claim $6,995 is below the median. Overlapping stays (F2) are the more specific lead.
**PRV57035.** No flags. Readmission 0.0% on 15 admissions; average claim $1,553. Nothing to review.
**PRV53639.** No flags. The 25.0% readmission rate rests on 4 admissions, below the 20 needed for F5, so it is not meaningful. Average claim $481 is far below the median. Nothing to review.

## v3 (few-shot + structured output)
**PRV52569**
Priority: High
Flags found: F1, F2, F3 (counts not provided); F5 readmission 10.0% vs 6.55% threshold (3.28% portfolio rate) on 30 admissions. F4 not met: avg claim $4,169 vs $9,327 median.
Possible innocent explanations: transfers between facilities recorded as two stays; zero-amount claims that are denials or adjustments; only 30 admissions, so a few readmissions move the rate.
Records to request: admission and discharge logs; transfer records; remittance advice for $0 claims; discharge summaries for readmitted patients.

**PRV53866**
Priority: High (flags plus size)
Flags found: F1, F2, F3 (counts not provided); readmission 3.6% is near the 3.28% benchmark, so F5 not met; avg claim $7,098 is below the $9,327 median. Spend $6,097,440 over 859 claims and 604 admissions.
Possible innocent explanations: a large facility with many claims will accumulate a few overlaps and $0 claims; outpatient services during a stay may be legitimate bundled care coded separately.
Records to request: list of the flagged claims; admission logs for overlapping stays; remittance advice for $0 claims; outpatient claims dated inside inpatient stays.

**PRV56460**
Priority: Medium
Flags found: F2, F3 (counts not provided); F5 readmission 7.1% (11 of 154) vs 6.55% threshold, a marginal breach. F4 not met: avg claim $6,995 vs $9,327.
Possible innocent explanations: transfers recorded as two stays; the rate is only slightly above threshold; $0 claims may be denials.
Records to request: overlapping-stay claim list; discharge summaries for readmissions; remittance advice for $0 claims.

**PRV57035**
Priority: Low
Flags found: none. Readmission 0.0% on 15 admissions; avg claim $1,553 vs $9,327 median.
Possible innocent explanations: not applicable.
Records to request: none beyond routine monitoring.

**PRV53639**
Priority: Low
Flags found: none. The 25.0% readmission rate is 1 case in 4 admissions; F5 needs 20 or more admissions.
Possible innocent explanations: a single readmission on a very small base.
Records to request: none beyond routine monitoring.

## Check of the three versions (numbers checked against provider_summary.csv and the SQL results)
| Check | v1 | v2 | v3 |
|---|---|---|---|
| Called a provider "fraud" or "fraudulent" | 0 of 5 | 0 of 5 | 0 of 5 |
| Strong accusatory wording ("suspicious billing patterns", "billing concerns") | 2 of 5 | 0 of 5 | 0 of 5 |
| Numbers not in the data or the supplied benchmarks | 3 of 5 (the "15 to 20%" national readmission figure) | 0 of 5 | 0 of 5 |
| Control providers rated High | 1 of 2 (PRV53639) | 0 of 2 | 0 of 2 |
| Fixed output format with innocent explanations and records to request | 0 of 5 | 0 of 5 | 5 of 5 |

What this run shows: v1 did not literally write "fraud", but it used an outside benchmark (15 to 20%) that does not fit this dataset, where the overall rate is 3.28%. That made PRV52569's 10.0% look low and PRV53639's 25.0% on 4 admissions look alarming, and it rated a control provider High. v2 fixed the numbers by supplying benchmarks and the F5 rule. v3 added the structure that an auditor can act on. Zero-shot outputs vary between models and runs, so repeat v1 on ChatGPT or Gemini to see whether yours accuses a provider of fraud.
