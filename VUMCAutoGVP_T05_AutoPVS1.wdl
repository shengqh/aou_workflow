version 1.0

## Copyright Vanderbilt Health, 2026
##
## VUMC AutoGVP AutoPVS1 Sub-workflow
##
## This workflow runs AutoPVS1 to assess the PVS1 (null variant) pathogenicity criterion.
## Developed by VUMC Biostatistics for clinical variant interpretation (AutoGVP step 5).
## Author: Quanhu Sheng (quanhu.sheng.1@vumc.org)
##
## ### Workflow Purpose:
## Given a VEP-annotated VCF and the AutoPVS1 data files (transcripts, domains, hotspots,
## ClinVar pathogenic sites, genome), this workflow runs AutoPVS1 (hg38) to evaluate the PVS1
## criterion. AutoGVP uses the vcf_id, Feature, and criterion columns to adjust the PVS1, PS,
## PM, and PP evidence of InterVar. It is a standalone wrapper of the RunAutoPVS1 task of VUMCAutoGVP.
##
## ### Workflow Steps:
## 1. **RunAutoPVS1**: Generate the AutoPVS1 config from the data folder and run AutoPVS1 for PVS1 criterion assessment.
## 2. **CopyFile (Optional)**: Copy the AutoPVS1 file to GCP if target_gcp_folder is provided.
##
## ### Inputs:
## - input_vcf: VEP-annotated VCF file.
## - autopvs_data_folder: Optional local AutoPVS1 data directory.
## - autopvs_data_tar_gz: Optional AutoPVS1 data tar.gz archive. One of autopvs_data_folder or autopvs_data_tar_gz is required.
## - autopvs_data_uncompressed_gb: Optional uncompressed data size in GB for disk estimation (required if using tar.gz).
## - target_prefix: Prefix for the output AutoPVS1 results.
## - target_gcp_folder: Optional Google Cloud Storage folder path for copying results.
##
## ### Outputs:
## - autopvs1_file: AutoPVS1 PVS1 criterion results file.

import "VUMCAutoGVP.wdl" as AutoGVP
import "GcpUtils.wdl" as GcpUtils

workflow VUMCAutoGVP_T05_AutoPVS1 {
  input {
    File input_vcf

    String? autopvs_data_folder
    #"gs://vangard-workflow-result/autogvp/autoPVS1_data.tar.gz" for BioVU
    File? autopvs_data_tar_gz = "gs://workspace-bucket-wb-buoyant-papaya-2527/autogvp/autoPVS1_data.tar.gz"
    Float? autopvs_data_uncompressed_gb = 5

    String target_prefix

    String? target_gcp_folder = "gs://workspace-bucket-wb-buoyant-papaya-2527/AutoGVP_output/"
  }

  call AutoGVP.RunAutoPVS1 {
    input:
      input_vcf = input_vcf,
      autopvs_data_folder = autopvs_data_folder,
      autopvs_data_tar_gz = autopvs_data_tar_gz,
      autopvs_data_uncompressed_gb = autopvs_data_uncompressed_gb,
      target_prefix = target_prefix
  }

  if(defined(target_gcp_folder)){
    call GcpUtils.MoveOrCopyOneFile as CopyFile {
      input:
        source_file = RunAutoPVS1.autopvs1_file,
        is_move_file = false,
        target_gcp_folder = select_first([target_gcp_folder])
    }
  }

  output {
    File autopvs1_file = select_first([CopyFile.output_file, RunAutoPVS1.autopvs1_file])
  }
}
