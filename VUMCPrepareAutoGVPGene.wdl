version 1.0

## Copyright Vanderbilt Health, 2026
##
## VUMC AutoGVP AoU Gene Variant Preparation Workflow
##
## This workflow prepares AoU short-read WGS variants for AutoGVP by
## resolving a gene locus, filtering a Hail VDS,
## converting it to a dense Hail MatrixTable, exporting compressed VCF
## outputs, and copying results to a target GCS folder.
## Developed by VUMC Biostatistics for clinical variant interpretation (AutoGVP, All of Us data).
## Author: Quanhu Sheng (quanhu.sheng.1@vumc.org)
##
## ### Workflow Purpose:
## AoU short-read WGS variants in Hail VDS format are subset to a selected
## gene locus and prepared as Hail MatrixTable and VCF files for AutoGVP
## downstream analysis and data delivery.
##
## ### Workflow Steps:
## 1. **GetGeneLocus**: Resolves the gene symbol, with flanking bases, to a genomic interval.
## 2. **Filter VDS by Interval**: Reads and subsets the input AoU VDS, optionally keeping only
##    PASS variants.
## 3. **Dense Matrix Export**: Converts the filtered VDS to a dense Hail MatrixTable,
##    optionally splitting multiallelic sites into biallelic variants.
## 4. **VCF Export**: Exports variant calls to compressed VCF and sites-only VCF outputs,
##    optionally keeping only the GT format field.
## 5. **Result Copy**: Copies generated files to the target GCS folder.
##
## ### Inputs:
## - google_project_id: Google project ID used to access the AoU data.
## - input_vds: Path to the input AoU short-read WGS VDS. Defaults to the AoU v9 VDS.
## - reference_genome: Reference genome version for Hail. Default is "GRCh38".
## - gene_symbol: Gene symbol used to resolve the target genomic interval. Default is "ATM".
## - frank_bases: Number of flanking bases added around the gene locus. Default is 5000.
## - output_prefix: Prefix for output VDS, MatrixTable, and VCF files.
## - pass_only: Whether to keep only PASS variants. Default is true.
## - multiallelic_to_biallelic: Whether to split multiallelic variants into biallelic variants. Default is true.
## - vcf_gt_only: Whether to keep only the GT field in the exported VCF. Default is true.
## - target_gcp_folder: GCP folder path to write output files.
##
## ### Outputs:
## - output_vds: GCS path to the filtered output VDS.
## - output_hailmatrix: GCS path to the output Hail MatrixTable.
## - output_vcf / output_vcf_index: Compressed VCF and index.
## - output_sitesOnly_vcf / output_sitesOnly_vcf_index: Sites-only VCF and index.

import "BioUtils.wdl" as BioUtils
import "VUMCPrepareAutoGVP.wdl" as PrepareAutoGVP

workflow VUMCPrepareAutoGVP {
  input {
    String google_project_id = "wb-buoyant-papaya-2527"

    String input_vds = "gs://vwb-aou-datasets-controlled/v9/wgs/short_read/snpindel/vds/hail.vds"
    
    String reference_genome = "GRCh38"

    String gene_symbol = "ATM"

    Int frank_bases = 5000

    String output_prefix = "ATM_AoU"

    Boolean pass_only = true

    Boolean multiallelic_to_biallelic = true

    Boolean vcf_gt_only = true

    String target_gcp_folder = "gs://workspace-bucket-wb-buoyant-papaya-2527/01_ATM_variants_data/"
  }

  call BioUtils.GetGeneLocus {
    input:
      gene_symbol = "~{gene_symbol}",
      frank_bases = frank_bases,
      localHub = true
  }

  call PrepareAutoGVP.VUMCPrepareAutoGVP {
    input:
      google_project_id = google_project_id,
      input_vds = input_vds,
      reference_genome = reference_genome,
      interval =GetGeneLocus.gene_interval,
      pass_only = pass_only,
      multiallelic_to_biallelic = multiallelic_to_biallelic,
      vcf_gt_only = vcf_gt_only,
      output_prefix = output_prefix,
      target_gcp_folder = target_gcp_folder
  }

  output {
    String output_vds = VUMCPrepareAutoGVP.output_vds
    String output_hailmatrix = VUMCPrepareAutoGVP.output_hailmatrix
    File output_vcf = VUMCPrepareAutoGVP.output_vcf
    File output_vcf_index = VUMCPrepareAutoGVP.output_vcf_index
    File output_sitesOnly_vcf = VUMCPrepareAutoGVP.output_sitesOnly_vcf
    File output_sitesOnly_vcf_index = VUMCPrepareAutoGVP.output_sitesOnly_vcf_index
  }
}
