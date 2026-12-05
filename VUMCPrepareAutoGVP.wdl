version 1.0

## Copyright Vanderbilt Health, 2026
##
## VUMC AutoGVP AoU Variant Preparation Workflow
##
## This workflow prepares AoU short-read WGS variant data for AutoGVP by
## filtering a Hail VDS to a target genomic interval, converting the subset
## to a dense Hail MatrixTable, exporting compressed VCF files, and writing
## the results into a designated GCS output folder.
## Developed by VUMC Biostatistics for population genetics analysis.
## Author: Quanhu Sheng (quanhu.sheng.1@vumc.org)
##
## ### Workflow Purpose:
## AoU short-read WGS variants are subset to a user-specified genomic region
## and converted into dense MatrixTable and VCF formats suitable for AutoGVP
## downstream interpretation and data delivery.
##
## ### Workflow Steps:
## 1. **FilterVDS**: Reads the input AoU VDS and subsets it to the target genomic interval.
## 2. **VDS_to_HailMatrix**: Converts the filtered VDS to a dense Hail MatrixTable,
##    optionally keeping only PASS variants and splitting multiallelic variants.
## 3. **ExportVCF**: Exports variant calls to compressed VCF outputs,
##    including a standard VCF and a sites-only VCF.
## 4. **CopyFile**: Copies the VCF and index files to the target GCS folder.
##
## ### Inputs:
## - google_project_id: GCP project used for requester-pays access to the AoU data.
## - input_vds: Path to the input AoU short-read WGS VDS. Defaults to the AoU v9 VDS.
## - reference_genome: Reference genome version used by Hail. Default is
##   "GRCh38".
## - interval: Genomic interval to retain (e.g., "chr11:108217804-108374102"). It is
##   resolved beforehand because AoU workflows cannot download gene annotation files.
## - output_prefix: Prefix for output VDS, MatrixTable, and VCF filenames.
## - pass_only: Whether to keep only PASS variants in the MatrixTable. Default is true.
## - multiallelic_to_biallelic: Whether to split multiallelic variants. Default is true.
## - vcf_gt_only: Whether to keep only the GT field in the exported VCF. Default is true.
## - target_gcp_folder: GCP folder path used to write output files.
##
## ### Outputs:
## - output_vds: GCS path to the filtered output VDS.
## - output_hailmatrix: GCS path to the dense Hail MatrixTable.
## - output_vcf / output_vcf_index: Compressed VCF and index.
## - output_sitesOnly_vcf / output_sitesOnly_vcf_index: Sites-only VCF and
##   index.

import "VUMCVDSFilterByInterval.wdl" as Filter
import "VUMCVDSToHailMatrix.wdl" as ToHailMatrix
import "VUMCHailMatrixToVCF.wdl" as ToVCF
import "GcpUtils.wdl" as GcpUtils

workflow VUMCPrepareAutoGVP {
  input {
    String google_project_id = "wb-buoyant-papaya-2527"

    String input_vds = "gs://vwb-aou-datasets-controlled/v9/wgs/short_read/snpindel/vds/hail.vds"
    
    String reference_genome = "GRCh38"

    # I tried to get the gene locus for ATM, but since AllOfUs forbidded the workflow to download 
    # database files, we will have to run the workflow VUMCGetGeneLocus first to get the gene locus 
    # for ATM in Terra, and then use the interval to filter the VDS.
    # String? gene_symbol = "ATM"
    # Int frank_bases = 5000

    String interval = "chr11:108217804-108374102"

    String output_prefix = "ATM_AoU"

    Boolean pass_only = true

    Boolean multiallelic_to_biallelic = true

    Boolean vcf_gt_only = true

    String target_gcp_folder = "gs://workspace-bucket-wb-buoyant-papaya-2527/01_ATM_variants_data/"
  }

  call Filter.FilterVDS as FilterVDS {
    input:
      google_project_id = google_project_id,
      input_vds = input_vds,
      reference_genome = reference_genome,
      interval = interval,
      output_prefix = output_prefix,
      target_gcp_folder = target_gcp_folder
  }

  call ToHailMatrix.VDS_to_HailMatrix as VDS_to_HailMatrix {
    input:
      google_project_id = google_project_id,
      input_vds = FilterVDS.output_vds,
      reference_genome = reference_genome,
      pass_only = pass_only,      
      multiallelic_to_biallelic = multiallelic_to_biallelic,
      target_gcp_folder = target_gcp_folder
  }

  call ToVCF.ExportVCF as ExportVCF {
    input:
      input_hailmatrix = VDS_to_HailMatrix.output_hailmatrix,
      google_project_id = google_project_id, 
      reference_genome = reference_genome,
      pass_only = false,
      multiallelic_to_biallelic = false,
      gt_only = vcf_gt_only
  }

  call GcpUtils.MoveOrCopyFiles as CopyFile {
    input:
      source_file1 = ExportVCF.output_vcf,
      source_file2 = ExportVCF.output_vcf_index,
      source_file3 = ExportVCF.output_sitesOnly_vcf,
      source_file4 = ExportVCF.output_sitesOnly_vcf_index,
      is_move_file = false,
      target_gcp_folder = target_gcp_folder
  }

  output {
    String output_vds = FilterVDS.output_vds
    String output_hailmatrix = VDS_to_HailMatrix.output_hailmatrix
    File output_vcf = select_first([CopyFile.output_file1, ExportVCF.output_vcf])
    File output_vcf_index = select_first([CopyFile.output_file2, ExportVCF.output_vcf_index])
    File output_sitesOnly_vcf = select_first([CopyFile.output_file3, ExportVCF.output_sitesOnly_vcf])
    File output_sitesOnly_vcf_index = select_first([CopyFile.output_file4, ExportVCF.output_sitesOnly_vcf_index])
  }
}
