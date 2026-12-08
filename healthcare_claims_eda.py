"""
UnitedHealthcare Medicare Claims — Python EDA
Matches the presentation's Part 3 outputs:
- claims_clean.csv
- provider_summary.csv
- EDA charts and a one-page summary
Uses pandas, NumPy, Matplotlib and Seaborn.

Run:
  python healthcare_claims_eda.py --data-dir "C:/path/to/your/csvs"

Expected source CSVs in --data-dir:
  Beneficiarydata.csv, Inpatientdata.csv, Outpatientdata.csv, Provider.csv

Only use aggregated provider_summary.csv for AI prompts. Do not send
claims_clean.csv or beneficiary-level records to an AI service.
"""
from pathlib import Path
import argparse
import numpy as np
import pandas as pd
import matplotlib.pyplot as plt
import seaborn as sns

DATE_COLS_BENE = ["DOB", "DOD"]
DATE_COLS_CLAIM = ["ClaimStartDt", "ClaimEndDt", "AdmissionDt", "DischargeDt"]
CHRONIC_COLS = [
    "ChronicCond_Alzheimer", "ChronicCond_Heartfailure",
    "ChronicCond_KidneyDisease", "ChronicCond_Cancer",
    "ChronicCond_ObstrPulmonary", "ChronicCond_Depression",
    "ChronicCond_Diabetes", "ChronicCond_IschemicHeart",
    "ChronicCond_Osteoporasis", "ChronicCond_rheumatoidarthritis",
    "ChronicCond_stroke",
]
NEEDED_CLAIM_COLS = [
    "BeneID", "ClaimID", "ClaimStartDt", "ClaimEndDt", "Provider",
    "InscClaimAmtReimbursed", "AttendingPhysician", "OperatingPhysician",
    "OtherPhysician", "DeductibleAmtPaid", "ClmAdmitDiagnosisCode",
    "DiagnosisGroupCode",
]

def clean_id(series):
    return series.astype("string").str.strip().replace({"": pd.NA, "NA": pd.NA, "nan": pd.NA})

def read_csv(path):
    return pd.read_csv(path, low_memory=False)

def main():
    parser = argparse.ArgumentParser(description="Healthcare claims EDA and feature engineering")
    parser.add_argument("--data-dir", required=True, help="Folder containing the four source CSVs")
    parser.add_argument("--output-dir", default=None, help="Output folder (default: <data-dir>/python_eda_outputs)")
    args = parser.parse_args()
    data_dir = Path(args.data_dir)
    out_dir = Path(args.output_dir) if args.output_dir else data_dir / "python_eda_outputs"
    out_dir.mkdir(parents=True, exist_ok=True)

    bene = read_csv(data_dir / "Beneficiarydata.csv")
    ip = read_csv(data_dir / "Inpatientdata.csv")
    op = read_csv(data_dir / "Outpatientdata.csv")
    provider_src = read_csv(data_dir / "Provider.csv")

    # Standardize identifiers and numeric fields.
    for df in (bene, ip, op):
        for col in ["BeneID", "Provider"]:
            if col in df.columns:
                df[col] = clean_id(df[col])
    for col in ["DOB", "DOD"]:
        bene[col] = pd.to_datetime(bene[col], errors="coerce")
    for df in (ip, op):
        for col in DATE_COLS_CLAIM:
            if col in df.columns:
                df[col] = pd.to_datetime(df[col], errors="coerce")
        for col in ["InscClaimAmtReimbursed", "DeductibleAmtPaid"]:
            if col in df.columns:
                df[col] = pd.to_numeric(df[col], errors="coerce")
        for col in ["ClaimID", "AttendingPhysician", "OperatingPhysician", "OtherPhysician",
                    "ClmAdmitDiagnosisCode", "DiagnosisGroupCode"]:
            if col in df.columns:
                df[col] = clean_id(df[col])
    for col in CHRONIC_COLS:
        if col in bene.columns:
            # Source encoding: 1 = condition present; 2 = absent.
            raw = pd.to_numeric(bene[col], errors="coerce")
            bene[col] = raw.eq(1).astype("int8")
    bene["RenalDiseaseIndicator"] = clean_id(bene["RenalDiseaseIndicator"])

    # Align the IP and OP schemas before appending.
    ip["ClaimType"] = "IP"
    op["ClaimType"] = "OP"
    for col in ["AdmissionDt", "DischargeDt", "DiagnosisGroupCode"]:
        if col not in op.columns:
            op[col] = pd.NaT if col.endswith("Dt") else pd.NA
    for col in ["ClmDiagnosisCode_1", "ClmDiagnosisCode_2", "ClmDiagnosisCode_3",
                "ClmDiagnosisCode_4", "ClmDiagnosisCode_5", "ClmDiagnosisCode_6",
                "ClmDiagnosisCode_7", "ClmDiagnosisCode_8", "ClmDiagnosisCode_9",
                "ClmDiagnosisCode_10", "ClmProcedureCode_1", "ClmProcedureCode_2",
                "ClmProcedureCode_3", "ClmProcedureCode_4", "ClmProcedureCode_5",
                "ClmProcedureCode_6"]:
        if col not in ip.columns: ip[col] = pd.NA
        if col not in op.columns: op[col] = pd.NA

    claims = pd.concat([ip, op], ignore_index=True, sort=False)
    claims["InscClaimAmtReimbursed"] = pd.to_numeric(claims["InscClaimAmtReimbursed"], errors="coerce").fillna(0)
    claims["DeductibleAmtPaid"] = pd.to_numeric(claims["DeductibleAmtPaid"], errors="coerce")
    claims["ClaimMonth"] = claims["ClaimStartDt"].dt.to_period("M").astype("string")
    claims["ClaimYear"] = claims["ClaimStartDt"].dt.year
    claims["ClaimAgeDays"] = (claims["ClaimEndDt"] - claims["ClaimStartDt"]).dt.days

    # Beneficiary features (DOB is only used for local feature creation; do not export to AI).
    bene["Age"] = ((pd.Timestamp("2009-12-31") - bene["DOB"]).dt.days / 365.2425).round(1)
    bene["AgeBand"] = pd.cut(bene["Age"], bins=[-1,64,74,84,120],
                             labels=["<65","65-74","75-84","85+"])
    bene["DeceasedFlag"] = bene["DOD"].notna().astype("int8")
    bene["ChronicConditionCount"] = bene[CHRONIC_COLS].sum(axis=1)
    bene_small = bene[["BeneID","Gender","Race","RenalDiseaseIndicator","State","County",
                       "Age","AgeBand","DeceasedFlag","ChronicConditionCount"]].copy()

    # Readmission feature: previous discharge for same beneficiary; first admission is not a readmission.
    ip_sort = ip.sort_values(["BeneID","AdmissionDt","ClaimID"]).copy()
    ip_sort["PreviousDischargeDt"] = ip_sort.groupby("BeneID")["DischargeDt"].shift(1)
    ip_sort["GapDays"] = (ip_sort["AdmissionDt"] - ip_sort["PreviousDischargeDt"]).dt.days
    ip_sort["Readmission30d"] = ip_sort["GapDays"].between(0,30).fillna(False).astype("int8")
    ip_sort["LOS_Days"] = (ip_sort["DischargeDt"] - ip_sort["AdmissionDt"]).dt.days
    ip_sort["LOS_Days"] = ip_sort["LOS_Days"].clip(lower=0)
    ip_sort["LOS_Days_1min"] = ip_sort["LOS_Days"].clip(lower=1)
    ip_sort["LOS_Band"] = pd.cut(ip_sort["LOS_Days"],
        bins=[-1,0,3,7,14,np.inf], labels=["0 days","1-3 days","4-7 days","8-14 days","15+ days"])

    # Claim-level F1: outpatient claim starts strictly within an inpatient stay.
    op_dates = op[["BeneID","ClaimID","ClaimStartDt","Provider","InscClaimAmtReimbursed"]].copy()
    ip_intervals = ip[["BeneID","AdmissionDt","DischargeDt"]].dropna()
    f1_ids = set()
    # Per-beneficiary sorted interval lookup (avoids a large many-to-many join).
    intervals_by_bene = {
        bene_id: group.sort_values("AdmissionDt")[["AdmissionDt","DischargeDt"]].reset_index(drop=True)
        for bene_id, group in ip_intervals.groupby("BeneID", sort=False)
    }
    for bene_id, op_group in op_dates.dropna(subset=["BeneID","ClaimStartDt"]).groupby("BeneID", sort=False):
        stays = intervals_by_bene.get(bene_id)
        if stays is None or stays.empty:
            continue
        stay_starts = stays["AdmissionDt"].to_numpy(dtype="datetime64[ns]")
        stay_ends = stays["DischargeDt"].to_numpy(dtype="datetime64[ns]")
        op_starts = op_group["ClaimStartDt"].to_numpy(dtype="datetime64[ns]")
        # Candidate is the latest admission at or before each outpatient start.
        positions = np.searchsorted(stay_starts, op_starts, side="left") - 1
        valid = positions >= 0
        matched = np.zeros(len(op_group), dtype=bool)
        matched[valid] = op_starts[valid] < stay_ends[positions[valid]]
        f1_ids.update(op_group.loc[matched, "ClaimID"].dropna().astype(str).tolist())

    claims["F3_ZeroAmount"] = claims["InscClaimAmtReimbursed"].eq(0).astype("int8")
    claims["F1_OutpatientDuringStay"] = 0
    claims.loc[(claims["ClaimType"].eq("OP")) & claims["ClaimID"].astype("string").isin(f1_ids),
               "F1_OutpatientDuringStay"] = 1
    claims["F2_OverlappingInpatientStay"] = 0
    f2_ids = set(ip_sort.loc[ip_sort["AdmissionDt"].lt(ip_sort["PreviousDischargeDt"]), "ClaimID"].dropna().astype(str))
    claims.loc[(claims["ClaimType"].eq("IP")) & claims["ClaimID"].astype("string").isin(f2_ids),
               "F2_OverlappingInpatientStay"] = 1

    # Merge beneficiary features; keep DOB/DOD out of the cleaned output.
    claims = claims.merge(bene_small, on="BeneID", how="left", validate="many_to_one")
    claims = claims.merge(ip_sort[["ClaimID","LOS_Days","LOS_Days_1min","LOS_Band","GapDays","Readmission30d"]],
                          on="ClaimID", how="left", validate="many_to_one")
    claims["DiagnosisCodeCount"] = claims[[f"ClmDiagnosisCode_{i}" for i in range(1,11)]].notna().sum(axis=1)
    claims["ProcedureCodeCount"] = claims[[f"ClmProcedureCode_{i}" for i in range(1,7)]].notna().sum(axis=1)

    # Provider-level summary and F1-F6.
    all_claims = claims.copy()
    ip_claims = all_claims[all_claims["ClaimType"].eq("IP")]
    provider = all_claims.groupby("Provider", dropna=False).agg(
        Claims=("ClaimID","count"),
        Patients=("BeneID","nunique"),
        Physicians=("AttendingPhysician","nunique"),
        TotalReimbursed=("InscClaimAmtReimbursed","sum"),
        AvgReimbursed=("InscClaimAmtReimbursed","mean"),
        IPReimbursed=("InscClaimAmtReimbursed",lambda s: s[all_claims.loc[s.index,"ClaimType"].eq("IP")].sum()),
        F1_Claims=("F1_OutpatientDuringStay","sum"),
        F2_Claims=("F2_OverlappingInpatientStay","sum"),
        F3_Claims=("F3_ZeroAmount","sum"),
    ).reset_index()
    provider["IPShareSpend"] = np.divide(provider["IPReimbursed"], provider["TotalReimbursed"],
                                         out=np.zeros(len(provider),dtype=float), where=provider["TotalReimbursed"].to_numpy()!=0)

    ip_provider_avg = ip_claims.groupby("Provider")["InscClaimAmtReimbursed"].mean()
    median_provider_ip_avg = ip_provider_avg.median()
    provider["AvgIPReimbursed"] = provider["Provider"].map(ip_provider_avg)
    provider["F4_HighAvgIP"] = (provider["AvgIPReimbursed"] > 2*median_provider_ip_avg).fillna(False).astype("int8")

    overall_readmit_rate = ip_sort["Readmission30d"].mean()
    readmit_provider = ip_sort.groupby("Provider").agg(
        Admissions=("ClaimID","count"), Readmissions=("Readmission30d","sum"),
        ReadmissionRate=("Readmission30d","mean")
    )
    provider = provider.merge(readmit_provider, on="Provider", how="left")
    provider["F5_HighReadmission"] = ((provider["Admissions"]>=20) &
        (provider["ReadmissionRate"]>2*overall_readmit_rate)).fillna(False).astype("int8")

    physician_provider_count = (all_claims.dropna(subset=["AttendingPhysician","Provider"])
        .query("AttendingPhysician != 'NA'").groupby("AttendingPhysician")["Provider"].nunique())
    multi_provider_physicians = set(physician_provider_count[physician_provider_count>=3].index)
    provider["F6_MultiProviderPhysician"] = provider["Provider"].isin(
        all_claims[all_claims["AttendingPhysician"].isin(multi_provider_physicians)]["Provider"].unique()).astype("int8")

    flag_cols = ["F1_Claims","F2_Claims","F3_Claims","F4_HighAvgIP","F5_HighReadmission","F6_MultiProviderPhysician"]
    provider["RiskScore"] = sum(provider[c].gt(0).astype("int8") for c in flag_cols)
    provider["Flags"] = provider.apply(lambda r: ",".join([
        f for f, c in zip(["F1","F2","F3","F4","F5","F6"],flag_cols) if r[c] > 0
    ]), axis=1)
    provider["OverallReadmissionRate"] = overall_readmit_rate
    provider["MedianProviderAvgIPClaim"] = median_provider_ip_avg

    # Save analysis-ready outputs. claims_clean contains claim-level IDs: keep local/secure.
    claims.to_csv(out_dir / "claims_clean.csv", index=False)
    provider.sort_values(["RiskScore","TotalReimbursed"], ascending=[False,False]).to_csv(
        out_dir / "provider_summary.csv", index=False)

    # EDA charts
    sns.set_theme(style="whitegrid")
    plt.figure(figsize=(9,5))
    claims.groupby("ClaimType")["InscClaimAmtReimbursed"].sum().plot(kind="bar")
    plt.title("Total reimbursement by claim type"); plt.ylabel("Reimbursement"); plt.tight_layout()
    plt.savefig(out_dir / "spend_by_claim_type.png", dpi=160); plt.close()

    plt.figure(figsize=(10,5))
    claims.dropna(subset=["ClaimMonth"]).groupby("ClaimMonth")["InscClaimAmtReimbursed"].sum().sort_index().plot()
    plt.title("Monthly reimbursement"); plt.ylabel("Reimbursement"); plt.xticks(rotation=45); plt.tight_layout()
    plt.savefig(out_dir / "monthly_spend.png", dpi=160); plt.close()

    plt.figure(figsize=(9,5))
    ip_sort["LOS_Band"].value_counts().sort_index().plot(kind="bar")
    plt.title("Inpatient admissions by length-of-stay band"); plt.ylabel("Admissions"); plt.tight_layout()
    plt.savefig(out_dir / "inpatient_los_bands.png", dpi=160); plt.close()

    plt.figure(figsize=(9,5))
    provider["RiskScore"].value_counts().sort_index().plot(kind="bar")
    plt.title("Provider count by audit risk score"); plt.ylabel("Providers"); plt.tight_layout()
    plt.savefig(out_dir / "providers_by_risk_score.png", dpi=160); plt.close()

    # Data quality and one-page summary (counts are computed from the user's files).
    provider_list = set(provider["Provider"].dropna())
    bene_list = set(bene["BeneID"].dropna())
    summary = [
        "UNITEDHEALTHCARE MEDICARE CLAIMS — PYTHON EDA SUMMARY",
        f"Beneficiaries: {bene['BeneID'].nunique():,}",
        f"Inpatient claims: {len(ip):,}",
        f"Outpatient claims: {len(op):,}",
        f"Combined claims: {len(claims):,}",
        f"Total reimbursed: ${claims['InscClaimAmtReimbursed'].sum():,.0f}",
        f"Unique providers in claims: {claims['Provider'].nunique():,}",
        f"Claims with unmatched beneficiary: {claims['Gender'].isna().sum():,}",
        f"Claim rows with missing provider: {claims['Provider'].isna().sum():,}",
        f"Zero-reimbursement claims: {claims['F3_ZeroAmount'].sum():,}",
        f"Overall 30-day readmission rate: {overall_readmit_rate:.2%}",
        f"Median provider average IP reimbursement: ${median_provider_ip_avg:,.0f}",
        f"Providers with risk score >=2: {(provider['RiskScore']>=2).sum():,}",
        f"Provider summary rows: {len(provider):,}",
        "",
        "Interpretation: risk flags identify records for review; they do not establish fraud.",
        "Money analysis uses claim-level reimbursement, not beneficiary annual totals.",
        "Patient-level claims_clean.csv should not be sent to an AI service.",
    ]
    (out_dir / "eda_summary.txt").write_text("\n".join(summary), encoding="utf-8")
    print("\n".join(summary))
    print(f"\nOutputs saved to: {out_dir}")

if __name__ == "__main__":
    main()
