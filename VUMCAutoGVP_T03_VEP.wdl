version 1.0

## Copyright Vanderbilt Health, 2026
##
## VUMC AutoGVP VEP Annotation Sub-workflow
##
## This workflow annotates a VCF file using Ensembl VEP (Variant Effect Predictor).
## Developed by VUMC Biostatistics for clinical variant interpretation (AutoGVP step 3).
## Author: Quanhu Sheng (quanhu.sheng.1@vumc.org)
##
## ### Workflow Purpose:
## Given a gene-region VCF file, a GRCh38 reference genome, and a VEP cache, this workflow
## runs VEP offline to add transcript consequences, HGVS names, and canonical/pick flags.
## The VEP VCF is the input of the InterVar, ANNOVAR, AutoPVS1, and AutoGVP steps.
## It is a standalone wrapper of the RunVEP task of VUMCAutoGVP.
##
## ### Workflow Steps:
## 1. **RunVEP**: Annotate variants with VEP using the provided cache and reference genome.
## 2. **CopyFile (Optional)**: Copy the VEP VCF to GCP if target_gcp_folder is provided.
##
## ### Inputs:
## - input_vcf: Input VCF file to annotate.
## - genome_fasta: Reference genome FASTA file. Defaults to GRCh38.p13 in the workspace bucket.
## - genome_fasta_fai: Reference genome FASTA index file. Defaults to the index of the default FASTA.
## - vep_cache_folder: Optional local VEP cache directory.
## - vep_cache_tar_gz: Optional VEP cache tar.gz archive. Defaults to the VEP 104 GRCh38 cache in the workspace bucket.
## - vep_cache_uncompressed_gb: Optional uncompressed VEP cache size in GB for disk estimation. Defaults to 16.
## - target_prefix: Prefix for the output VEP-annotated VCF.
## - target_gcp_folder: Optional Google Cloud Storage folder path for copying results.
##
## ### Outputs:
## - vep_vcf: VEP-annotated VCF file.
##
## ### Notes:
## - If vep_cache_folder is defined, it is used instead of vep_cache_tar_gz.

import "VUMCAutoGVP.wdl" as AutoGVP
import "GcpUtils.wdl" as GcpUtils

workflow VUMCAutoGVP_T03_VEP {
  input {
    File input_vcf

    #"gs://"vangard-workflow-result/autogvp/GRCh38.p13.genome.fa" for BioVU
    File genome_fasta = "gs://workspace-bucket-wb-buoyant-papaya-2527/autogvp/GRCh38.p13.genome.fa" 

    #"gs://vangard-workflow-result/autogvp/GRCh38.p13.genome.fa.fai" for BioVU
    File genome_fasta_fai = "gs://workspace-bucket-wb-buoyant-papaya-2527/autogvp/GRCh38.p13.genome.fa.fai"
    
    String? vep_cache_folder
    #"gs://vangard-workflow-result/autogvp/homo_sapiens_vep_104_GRCh38.tar.gz" for BioVU
    File? vep_cache_tar_gz = "gs://workspace-bucket-wb-buoyant-papaya-2527/autogvp/homo_sapiens_vep_104_GRCh38.tar.gz"
    Float? vep_cache_uncompressed_gb = 20

    String target_prefix

    String? target_gcp_folder = "gs://workspace-bucket-wb-buoyant-papaya-2527/AutoGVP_output/"
  }

  call AutoGVP.RunVEP {
    input:
      input_vcf = input_vcf,
      genome_fasta = genome_fasta,
      genome_fasta_fai = genome_fasta_fai,
      vep_cache_folder = vep_cache_folder,
      vep_cache_tar_gz = vep_cache_tar_gz,
      vep_cache_uncompressed_gb = vep_cache_uncompressed_gb,
      target_prefix = target_prefix
  }

  if(defined(target_gcp_folder)){
    call GcpUtils.MoveOrCopyOneFile as CopyFile {
      input:
        source_file = RunVEP.vep_vcf,
        is_move_file = false,
        target_gcp_folder = select_first([target_gcp_folder])
    }
  }

  output {
    File vep_vcf = select_first([CopyFile.output_file, RunVEP.vep_vcf])
  }
}
