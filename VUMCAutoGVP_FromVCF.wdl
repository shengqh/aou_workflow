version 1.0

## Copyright Vanderbilt Health, 2026
##
## VUMC AutoGVP From Sites VCF Pipeline
##
## This workflow performs automated germline variant pathogenicity assessment
## from a gene sites VCF file by integrating VEP, InterVar, ANNOVAR, AutoPVS1,
## and ClinVar annotations with AutoGVP.
## Developed by VUMC Biostatistics for clinical variant interpretation.
## Author: Quanhu Sheng (quanhu.sheng.1@vumc.org)
##
## ### Workflow Purpose:
## Given a gene sites VCF file (for example, the output of VUMCPrepareAutoGVPGene), this
## workflow annotates the variants with multiple tools and produces a combined
## pathogenicity assessment. Gene locus lookup and region extraction are not performed,
## so the input VCF should already be restricted to the gene of interest.
## Supports both local folder and cloud tar.gz inputs for the VEP cache, ANNOVAR DB, and AutoPVS1 data.
##
## ### Workflow Steps:
## 1. **RunVEP**: Annotate with VEP (Variant Effect Predictor).
## 2. **RunInterVar**: Run InterVar for clinical variant interpretation (parallel with 3, 4).
## 3. **RunAnnovarGene**: Run ANNOVAR refGene annotation (parallel with 2, 4).
## 4. **RunAutoPVS1**: Run AutoPVS1 for PVS1 criterion assessment (parallel with 2, 3).
## 5. **RunAutoGVP**: Combine all annotations with the resolved ClinVar interpretations using AutoGVP.
## 6. **CopyFile (Optional)**: Copy the outputs to GCP if target_gcp_folder is provided.
##
## ### Inputs:
## - input_vcf: Gene sites VCF file to annotate.
## - genome_fasta: Reference genome FASTA file for VEP.
## - genome_fasta_fai: Reference genome FASTA index file.
## - vep_cache_folder: Optional local VEP cache directory.
## - vep_cache_tar_gz: Optional VEP cache tar.gz archive (cloud).
## - vep_cache_uncompressed_gb: Estimated uncompressed size of the VEP cache in GB (required if using tar.gz).
## - annovar_db_folder: Optional local ANNOVAR database directory (used by InterVar).
## - annovar_db_tar_gz: Optional ANNOVAR database tar.gz archive (cloud, used by InterVar).
## - annovar_db_tar_folder_name: Optional folder name inside the ANNOVAR tar.gz archive (default "humandb").
## - annovar_db_uncompressed_gb: Estimated uncompressed size of the ANNOVAR database in GB (required if using tar.gz).
## - autopvs_data_folder: Optional local AutoPVS1 data directory.
## - autopvs_data_tar_gz: Optional AutoPVS1 data tar.gz archive (cloud).
## - autopvs_data_uncompressed_gb: Estimated uncompressed size of the AutoPVS1 data in GB (required if using tar.gz).
## - resolved_clinvar: Resolved ClinVar interpretations file (resolved-clinvar-*.tsv).
## - hgvs4variation_file: ClinVar HGVS4Variation file, used to update the InterVar PS1 and PM5 evidence.
## - variant_summary: ClinVar variant summary file.
## - submission_summary: ClinVar submission summary file.
## - target_prefix: Prefix for all output files.
## - target_gcp_folder: Optional GCP folder path for copying output files.
##
## ### Outputs:
## - vep_vcf: VEP-annotated VCF file.
## - intervar_file: InterVar interpretation results.
## - annovar_file: ANNOVAR refGene annotation results.
## - autopvs1_file: AutoPVS1 PVS1 criterion results.
## - autogvp_abridged_file: Final combined AutoGVP pathogenicity assessment.
##
## ### Notes:
## - Most reference inputs have defaults pointing to files in the workspace bucket.
## - The ANNOVAR step uses the refGene database bundled in its Docker image; annovar_db_* inputs are used by InterVar only.

import "VUMCAutoGVP.wdl" as VUMCAutoGVP
import "GcpUtils.wdl" as GcpUtils
import "WDLUtils.wdl" as WDLUtils

workflow VUMCAutoGVP_FromVCF {
  input {
    # Input Sites VCF from VUMCPrepareAutoGVPGene
    File input_vcf

    # VEP references
    File genome_fasta = "gs://workspace-bucket-wb-buoyant-papaya-2527/autogvp/GRCh38.p13.genome.fa"
    File genome_fasta_fai = "gs://workspace-bucket-wb-buoyant-papaya-2527/autogvp/GRCh38.p13.genome.fa.fai"
    
    String? vep_cache_folder
    File? vep_cache_tar_gz = "gs://workspace-bucket-wb-buoyant-papaya-2527/autogvp/homo_sapiens_vep_104_GRCh38.tar.gz"
    Float? vep_cache_uncompressed_gb = 16

    # Annovar database (tar.gz archive) for InterVar
    String? annovar_db_folder
    File? annovar_db_tar_gz = "gs://workspace-bucket-wb-buoyant-papaya-2527/autogvp/annovar_for_intervar.tar.gz"
    String? annovar_db_tar_folder_name = "humandb"
    Float? annovar_db_uncompressed_gb = 120

    # AutoPVS1 data
    String? autopvs_data_folder
    File? autopvs_data_tar_gz = "gs://workspace-bucket-wb-buoyant-papaya-2527/autogvp/autoPVS1_data.tar.gz"
    Float? autopvs_data_uncompressed_gb = 5

    # ClinVar references for AutoGVP
    File resolved_clinvar = "gs://workspace-bucket-wb-buoyant-papaya-2527/autogvp/resolved-clinvar-2026-06.tsv"
    File hgvs4variation_file = "gs://workspace-bucket-wb-buoyant-papaya-2527/autogvp/hgvs4variation-2026-07.txt.gz"
    File variant_summary = "gs://workspace-bucket-wb-buoyant-papaya-2527/autogvp/variant_summary_2026-06.txt.gz"
    File submission_summary = "gs://workspace-bucket-wb-buoyant-papaya-2527/autogvp/submission_summary_2026-06.txt.gz"

    # Output prefix
    String target_prefix

    # Optional GCP folder to copy final output
    String? target_gcp_folder = "gs://workspace-bucket-wb-buoyant-papaya-2527/AutoGVP_output/"
  }

  # Validate: at least one of vep_cache_folder or vep_cache_tar_gz must be provided
  if (!defined(vep_cache_folder) && !defined(vep_cache_tar_gz)) {
    call WDLUtils.FailWithMessage as ValidateVepCache {
      input:
        message = "Either vep_cache_folder or vep_cache_tar_gz must be provided."
    }
  }

  if (defined(vep_cache_tar_gz) && !defined(vep_cache_uncompressed_gb)) {
    call WDLUtils.FailWithMessage as ValidateVepCacheSize {
      input:
        message = "vep_cache_uncompressed_gb must be provided when using vep_cache_tar_gz."
    }
  }

  # Validate: at least one of annovar_db_folder or annovar_db_tar_gz must be provided
  if (!defined(annovar_db_folder) && !defined(annovar_db_tar_gz)) {
    call WDLUtils.FailWithMessage as ValidateAnnovarDb {
      input:
        message = "Either annovar_db_folder or annovar_db_tar_gz must be provided."
    }
  }

  if(defined(annovar_db_tar_gz) && !defined(annovar_db_uncompressed_gb)) {
    call WDLUtils.FailWithMessage as ValidateAnnovarDbSize {
      input:
        message = "annovar_db_uncompressed_gb must be provided when using annovar_db_tar_gz."
    }
  }

  # Validate: at least one of autopvs_data_folder or autopvs_data_tar_gz must be provided
  if (!defined(autopvs_data_folder) && !defined(autopvs_data_tar_gz)) {
    call WDLUtils.FailWithMessage as ValidateAutoPVS1Data {
      input:
        message = "Either autopvs_data_folder or autopvs_data_tar_gz must be provided."
    }
  }

  if(defined(autopvs_data_tar_gz) && !defined(autopvs_data_uncompressed_gb)) {
    call WDLUtils.FailWithMessage as ValidateAutoPVS1DataSize {
      input:
        message = "autopvs_data_uncompressed_gb must be provided when using autopvs_data_tar_gz."
    }
  }

  # Step 1: Run VEP
  call VUMCAutoGVP.RunVEP {
    input:
      input_vcf = input_vcf,
      genome_fasta = genome_fasta,
      genome_fasta_fai = genome_fasta_fai,
      vep_cache_folder = vep_cache_folder,
      vep_cache_tar_gz = vep_cache_tar_gz,
      vep_cache_uncompressed_gb = vep_cache_uncompressed_gb,
      target_prefix = target_prefix
  }

  # Steps 2, 3, 4 run in parallel (all depend only on VEP output)

  # Step 2: Run InterVar
  call VUMCAutoGVP.RunInterVar {
    input:
      input_vcf = RunVEP.vep_vcf,
      annovar_db_folder = annovar_db_folder,
      annovar_db_tar_gz = annovar_db_tar_gz,
      annovar_db_uncompressed_gb = annovar_db_uncompressed_gb,
      annovar_db_tar_folder_name = annovar_db_tar_folder_name,
      target_prefix = target_prefix
  }

  # Step 3: Run ANNOVAR
  call VUMCAutoGVP.RunAnnovarGene {
    input:
      input_vcf = RunVEP.vep_vcf,
      target_prefix = target_prefix
  }

  # Step 4: Run AutoPVS1
  call VUMCAutoGVP.RunAutoPVS1 {
    input:
      input_vcf = RunVEP.vep_vcf,
      autopvs_data_folder = autopvs_data_folder,
      autopvs_data_tar_gz = autopvs_data_tar_gz,
      autopvs_data_uncompressed_gb = autopvs_data_uncompressed_gb,
      target_prefix = target_prefix
  }

  # Step 5: Run AutoGVP (combines all annotations)
  call VUMCAutoGVP.RunAutoGVP {
    input:
      vep_vcf = RunVEP.vep_vcf,
      intervar_file = RunInterVar.intervar_file,
      annovar_file = RunAnnovarGene.annovar_file,
      autopvs1_file = RunAutoPVS1.autopvs1_file,
      resolved_clinvar = resolved_clinvar,
      hgvs4variation_file = hgvs4variation_file,
      variant_summary = variant_summary,
      submission_summary = submission_summary,
      target_prefix = target_prefix
  }

  if(defined(target_gcp_folder)){
    call GcpUtils.MoveOrCopyFiles as CopyFile {
      input:
        source_file1 = RunVEP.vep_vcf,
        source_file2 = RunInterVar.intervar_file,
        source_file3 = RunAnnovarGene.annovar_file,
        source_file4 = RunAutoPVS1.autopvs1_file,
        source_file5 = RunAutoGVP.autogvp_abridged_file,
        is_move_file = false,
        target_gcp_folder = select_first([target_gcp_folder])
    }
  }

  output {
    File vep_vcf = select_first([CopyFile.output_file1, RunVEP.vep_vcf])
    File intervar_file = select_first([CopyFile.output_file2, RunInterVar.intervar_file])
    File annovar_file = select_first([CopyFile.output_file3, RunAnnovarGene.annovar_file])
    File autopvs1_file = select_first([CopyFile.output_file4, RunAutoPVS1.autopvs1_file])
    File autogvp_abridged_file = select_first([CopyFile.output_file5, RunAutoGVP.autogvp_abridged_file])
  }
}
