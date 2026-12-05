version 1.0

## Copyright Vanderbilt Health, 2026
##
## VUMC AutoGVP InterVar Sub-workflow
##
## This workflow runs InterVar for ACMG/AMP clinical variant interpretation.
## Developed by VUMC Biostatistics for clinical variant interpretation (AutoGVP step 4).
## Author: Quanhu Sheng (quanhu.sheng.1@vumc.org)
##
## ### Workflow Purpose:
## Given a VEP-annotated VCF and an ANNOVAR database, this workflow runs InterVar (hg38)
## to classify variants according to ACMG/AMP guidelines. AutoGVP parses the
## "InterVar: InterVar and Evidence" column into evidence counts (PVS1, PS, PM, PP, BA1, BS, BP)
## and the original InterVar call. It is a standalone wrapper of the RunInterVar task of VUMCAutoGVP.
##
## ### Workflow Steps:
## 1. **ValidateAnnovarDb (Optional)**: Fail if neither annovar_db_folder nor annovar_db_tar_gz is provided.
## 2. **RunInterVar**: Run InterVar for clinical variant interpretation.
## 3. **CopyFile (Optional)**: Copy the InterVar file to GCP if target_gcp_folder is provided.
##
## ### Inputs:
## - input_vcf: VEP-annotated VCF file.
## - annovar_db_folder: Optional local ANNOVAR database directory.
## - annovar_db_tar_gz: Optional ANNOVAR database tar.gz archive. One of annovar_db_folder or annovar_db_tar_gz is required.
## - annovar_db_tar_folder_name: Optional folder name inside the ANNOVAR tar.gz archive (default "humandb").
## - annovar_db_uncompressed_gb: Optional uncompressed ANNOVAR database size in GB for disk estimation.
## - target_prefix: Prefix for the output InterVar results.
## - target_gcp_folder: Optional Google Cloud Storage folder path for copying results.
##
## ### Outputs:
## - intervar_file: InterVar interpretation results file (.hg38_multianno.txt.intervar).

import "VUMCAutoGVP.wdl" as AutoGVP
import "GcpUtils.wdl" as GcpUtils
import "WDLUtils.wdl" as WDLUtils

workflow VUMCAutoGVP_T04_InterVar {
  input {
    File input_vcf

    String? annovar_db_folder

    #"gs://vangard-workflow-result/autogvp/annovar_for_intervar.tar.gz" for BioVU
    File? annovar_db_tar_gz = "gs://workspace-bucket-wb-buoyant-papaya-2527/autogvp/annovar_for_intervar.tar.gz"
    String? annovar_db_tar_folder_name = "humandb"
    Float? annovar_db_uncompressed_gb = 120

    String target_prefix

    String? target_gcp_folder = "gs://workspace-bucket-wb-buoyant-papaya-2527/AutoGVP_output/"
  }

  # Validate: at least one of annovar_db_folder or annovar_db_tar_gz must be provided
  if (!defined(annovar_db_folder) && !defined(annovar_db_tar_gz)) {
    call WDLUtils.FailWithMessage as ValidateAnnovarDb {
      input:
        message = "Either annovar_db_folder or annovar_db_tar_gz must be provided."
    }
  }

  call AutoGVP.RunInterVar {
    input:
      input_vcf = input_vcf,
      annovar_db_folder = annovar_db_folder,
      annovar_db_tar_gz = annovar_db_tar_gz,
      annovar_db_uncompressed_gb = annovar_db_uncompressed_gb,
      annovar_db_tar_folder_name = annovar_db_tar_folder_name,
      target_prefix = target_prefix
  }

  if(defined(target_gcp_folder)){
    call GcpUtils.MoveOrCopyOneFile as CopyFile {
      input:
        source_file = RunInterVar.intervar_file,
        is_move_file = false,
        target_gcp_folder = select_first([target_gcp_folder])
    }
  }

  output {
    File intervar_file = select_first([CopyFile.output_file, RunInterVar.intervar_file])
  }
}
