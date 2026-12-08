# A2: Diagnosis code explainer (10 admitting diagnosis codes and 10 DRGs from the inpatient data)

Plain-English explanations for a non-clinical manager, with the official reference. DRG descriptions were checked on CMS MS-DRG definitions pages (cms.gov). ICD-9 descriptions are from the standard ICD-9-CM code tables; confirm each on your own lookup (for example icd9data.com) before scoring.

## Admitting diagnosis codes (ICD-9)
| Code | Admissions | Plain English | Reference description |
|---|---|---|---|
| 78605 | 397 | The patient had trouble breathing | Shortness of breath |
| 78650 | 380 | The patient came in with chest pain and no specific cause was recorded | Chest pain, unspecified |
| 486 | 335 | A lung infection (pneumonia) where the cause is not specified | Pneumonia, organism unspecified |
| 4280 | 261 | The heart is not pumping well and fluid builds up | Congestive heart failure, unspecified |
| V5789 | 239 | The stay was for rehabilitation care | Other specified rehabilitation procedure |
| 7802 | 233 | The patient fainted or collapsed | Syncope and collapse |
| 78097 | 208 | The patient was confused or less alert than normal | Altered mental status |
| 78079 | 196 | General tiredness or feeling unwell | Other malaise and fatigue |
| 78900 | 180 | Stomach pain with no specific location | Abdominal pain, unspecified site |
| 49121 | 172 | A long-term lung disease (COPD) flared up | Obstructive chronic bronchitis with acute exacerbation |

## DRGs (MS-DRG, per CMS definitions)
| DRG | Admissions | Plain English | Official title |
|---|---|---|---|
| 885 | 51 | Psychiatric illness such as psychosis | Psychoses |
| 187 | 49 | Fluid around the lungs, with complications | Pleural effusion with CC |
| 180 | 46 | Lung cancer or other lung tumours, with major complications | Respiratory neoplasms with MCC |
| 882 | 45 | Anxiety-type conditions (not depression) | Neuroses except depressive |
| 177 | 44 | Serious lung infections, with major complications | Respiratory infections and inflammations with MCC |
| 887 | 44 | Other mental health diagnoses | Other mental disorder diagnoses |
| 183 | 43 | Serious chest injury, with major complications | Major chest trauma with MCC |
| 179 | 43 | Lung infections without complications | Respiratory infections and inflammations without CC/MCC |
| 200 | 42 | Collapsed lung, with complications | Pneumothorax with CC |
| 203 | 42 | Bronchitis or asthma without complications | Bronchitis and asthma without CC/MCC |

CC = complication or comorbidity; MCC = major complication or comorbidity.

## Before and after (what is and is not done here)
The explanations above are the answer key. A blind before and after test needs a fresh AI run that has not seen the answers, so run these two prompts on your AI tool and score each answer as right or wrong against the table:
- v1: `Explain each of these ICD-9 diagnosis codes and DRGs in plain English for a non-clinical manager: [the 20 codes]`
- v2: v1 + `If you are not sure about a code, write "not sure" instead of guessing. One sentence per code.`
Record: wrong answers out of 20 for v1 and for v2. DRGs are the likely trouble spot because the title depends on the complication level (MCC, CC, none) and the number is easy to mix up with a neighbouring DRG (for example 183 is chest trauma, not a chest procedure).
