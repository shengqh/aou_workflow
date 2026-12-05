version 1.0

## Copyright Vanderbilt Health, 2026
##
## VUMC AutoGVP Run AutoGVP Sub-workflow
##
## This workflow runs AutoGVP to combine VEP, InterVar, ANNOVAR gnomAD, AutoPVS1,
## and ClinVar annotations into a final pathogenicity assessment.
## Developed by VUMC Biostatistics for clinical variant interpretation (AutoGVP step 7).
## Author: Quanhu Sheng (quanhu.sheng.1@vumc.org)
##
## ### Workflow Purpose:
## Given the outputs of VEP, InterVar, ANNOVAR, and AutoPVS1 together with the ClinVar
## references, this workflow runs AutoGVP in custom mode to produce the final pathogenicity
## call. The ClinVar call is used when one exists; otherwise the InterVar call is recalculated
## after the AutoPVS1 adjustment. It is a standalone wrapper of the RunAutoGVP task of VUMCAutoGVP.
##
## ### Workflow Steps:
## 1. **RunAutoGVP**: Combine all annotations into a final pathogenicity assessment.
## 2. **CopyFile (Optional)**: Copy the abridged AutoGVP file to GCP if target_gcp_folder is provided.
##
## ### Inputs:
## - vep_vcf: VEP-annotated VCF file.
## - intervar_file: InterVar interpretation results file.
## - annovar_file: ANNOVAR annotation results file.
## - autopvs1_file: AutoPVS1 PVS1 criterion results file.
## - clinvar_vcf: ClinVar VCF file.
## - selected_clinvar_submissions: Resolved ClinVar submissions file.
## - variant_summary: ClinVar variant summary file.
## - submission_summary: ClinVar submission summary file.
## - target_prefix: Prefix for the output AutoGVP results.
## - target_gcp_folder: Optional Google Cloud Storage folder path for copying results.
##
## ### Outputs:
## - autogvp_abridged_file: Abridged AutoGVP annotation table with the final pathogenicity call.

import "VUMCAutoGVP.wdl" as AutoGVP
import "GcpUtils.wdl" as GcpUtils

workflow VUMCAutoGVP_T07_AutoGVP {
  input {
    File vep_vcf
    File intervar_file
    File annovar_file
    File autopvs1_file

    File clinvar_vcf
    File selected_clinvar_submissions
    File variant_summary
    File submission_summary

    String target_prefix

    String? target_gcp_folder
  }

  call AutoGVP.RunAutoGVP {
    input:
      vep_vcf = vep_vcf,
      intervar_file = intervar_file,
      annovar_file = annovar_file,
      autopvs1_file = autopvs1_file,
      clinvar_vcf = clinvar_vcf,
      selected_clinvar_submissions = selected_clinvar_submissions,
      variant_summary = variant_summary,
      submission_summary = submission_summary,
      target_prefix = target_prefix
  }

  if(defined(target_gcp_folder)){
    call GcpUtils.MoveOrCopyOneFile as CopyFile {
      input:
        source_file = RunAutoGVP.autogvp_abridged_file,
        is_move_file = false,
        target_gcp_folder = select_first([target_gcp_folder])
    }
  }

  output {
    File autogvp_abridged_file = select_first([CopyFile.output_file, RunAutoGVP.autogvp_abridged_file])
  }
}
