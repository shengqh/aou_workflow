version 1.0

## Copyright Vanderbilt Health, 2026
##
## VUMC AutoGVP Extract VCF by Region Sub-workflow
##
## This workflow extracts variants from a VCF file that overlap with the regions of a BED file.
## Developed by VUMC Biostatistics for clinical variant interpretation (AutoGVP step 2).
## Author: Quanhu Sheng (quanhu.sheng.1@vumc.org)
##
## ### Workflow Purpose:
## Given a chromosome-based sites VCF file and the gene BED file from the previous step,
## this workflow keeps only the variants inside the gene regions, which reduces the work
## of all downstream annotation steps. It is a standalone wrapper of the ExtractVcfByRegion task of VUMCAutoGVP.
##
## ### Workflow Steps:
## 1. **ExtractVcfByRegion**: Extract variants overlapping the BED regions from the input VCF using bcftools, and index the result.
## 2. **CopyFile (Optional)**: Copy the filtered VCF to GCP if target_gcp_folder is provided.
##
## ### Inputs:
## - input_vcf: Input VCF file to filter.
## - input_vcf_index: Index file for the input VCF.
## - region_bed: BED file defining regions to extract.
## - output_prefix: Prefix for the output filtered VCF.
## - target_gcp_folder: Optional Google Cloud Storage folder path for copying results.
##
## ### Outputs:
## - filtered_vcf: VCF file containing only variants in the specified regions.
## - filtered_vcf_index: Index file for the filtered VCF.
##
## ### Notes:
## - Only the filtered VCF is copied to target_gcp_folder; its index is not.

import "VUMCAutoGVP.wdl" as AutoGVP
import "GcpUtils.wdl" as GcpUtils

workflow VUMCAutoGVP_T02_ExtractVcf {
  input {
    File input_vcf
    File input_vcf_index

    File region_bed
    
    String output_prefix

    String? target_gcp_folder = "gs://workspace-bucket-wb-buoyant-papaya-2527/AutoGVP_output/"
  }

  call AutoGVP.ExtractVcfByRegion {
    input:
      input_vcf = input_vcf,
      input_vcf_index = input_vcf_index,
      region_bed = region_bed,
      output_prefix = output_prefix
  }

  if(defined(target_gcp_folder)){
    call GcpUtils.MoveOrCopyOneFile as CopyFile {
      input:
        source_file = ExtractVcfByRegion.filtered_vcf,
        is_move_file = false,
        target_gcp_folder = select_first([target_gcp_folder])
    }
  }

  output {
    File filtered_vcf = select_first([CopyFile.output_file, ExtractVcfByRegion.filtered_vcf])
    File filtered_vcf_index = ExtractVcfByRegion.filtered_vcf_index
  }
}
