version 1.0

## Copyright Vanderbilt Health, 2026
##
## VUMC Hail MatrixTable to VCF Workflow
##
## This workflow exports variants from a Hail MatrixTable to compressed VCF
## format (bgzip + tabix). It supports optional PASS-only filtering,
## multi-allelic splitting to bi-allelic variants, GT-only entry export,
## automatic tabix index generation, and copying outputs to a target GCP
## folder.
## Developed by VUMC Biostatistics for population genetics analysis.
## Author: Quanhu Sheng (quanhu.sheng.1@vumc.org)
##
## ### Workflow Purpose:
## Variants in Hail MatrixTable format are exported to compressed VCF for
## downstream VCF-based analyses, with optional variant filtering and format
## simplification for broader interoperability.
##
## ### Workflow Steps:
## 1. **Read MatrixTable**: Reads the input Hail MatrixTable from GCS.
## 2. **Optional Processing**: Applies PASS-only filtering, GT-only export,
##    and multi-allelic to bi-allelic conversion when requested.
## 3. **Export VCF**: Exports variants and sites-only variants as bgzip-compressed VCF.
## 4. **Create Index**: Produces tabix indexes for both VCF outputs.
## 5. **Copy Files**: Moves or copies VCF and index files to target GCP folder.
##
## ### Inputs:
## - input_hailmatrix: Path to the input Hail MatrixTable (default: ATM_AoU).
## - google_project_id: GCP project ID used for requester-pays access to resources.
## - reference_genome: Reference genome version for Hail (default: "GRCh38").
## - output_prefix: Optional prefix for output VCF and index files (default: "ATM_AoU").
## - pass_only: Whether to retain only PASS variants. Default is false.
## - multiallelic_to_biallelic: Whether to split multi-allelic variants. Default is false.
## - gt_only: Whether to export GT as the only entry field. Default is true.
## - target_gcp_folder: GCS folder destination for output files.
##
## ### Outputs:
## - output_vcf: Path to the output compressed VCF (.vcf.bgz) in target folder.
## - output_vcf_index: Path to the tabix index (.vcf.bgz.tbi) in target folder.
## - output_sitesOnly_vcf: Path to the sites-only compressed VCF (.sitesOnly.vcf.bgz) in target folder.
## - output_sitesOnly_vcf_index: Path to the sites-only tabix index (.sitesOnly.vcf.bgz.tbi) in target folder.

import "GcpUtils.wdl" as GcpUtils

workflow VUMCHailMatrixToVCF {
  input {
    String input_hailmatrix = "gs://workspace-bucket-wb-buoyant-papaya-2527/00_ATM_variants_data/ATM_AoU.mt"
    String google_project_id = "wb-buoyant-papaya-2527"
    String? output_prefix = "ATM_AoU"
    String reference_genome = "GRCh38"

    Boolean pass_only = false
    Boolean multiallelic_to_biallelic = false
    Boolean gt_only = true

    String target_gcp_folder = "gs://workspace-bucket-wb-buoyant-papaya-2527/00_ATM_variants_data/"
  }

  call ExportVCF {
    input:
      input_hailmatrix = input_hailmatrix,
      output_prefix = output_prefix,
      google_project_id = google_project_id, 
      reference_genome = reference_genome,
      pass_only = pass_only,
      gt_only = gt_only,
      multiallelic_to_biallelic = multiallelic_to_biallelic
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
    File output_vcf = select_first([CopyFile.output_file1, ExportVCF.output_vcf])
    File output_vcf_index = select_first([CopyFile.output_file2, ExportVCF.output_vcf_index])
    File output_sitesOnly_vcf = select_first([CopyFile.output_file3, ExportVCF.output_sitesOnly_vcf])
    File output_sitesOnly_vcf_index = select_first([CopyFile.output_file4, ExportVCF.output_sitesOnly_vcf_index])
  }
}

task ExportVCF {
  input {
    String input_hailmatrix
    String? output_prefix
    String google_project_id
    String reference_genome

    Boolean pass_only
    Boolean multiallelic_to_biallelic
    Boolean gt_only

    String docker = "hailgenetics/hail:0.2.138-py3.13"
    Int cpu = 4
    Int memory_gb = 20
    Int disk_size = 20
  }

  Int total_memory_gb = memory_gb + 2

  String input_prefix = if defined(output_prefix) then output_prefix else sub(basename("~{input_hailmatrix}"), ".mt", "")
  String p1 = if pass_only then "~{input_prefix}.pass" else "~{input_prefix}"
  String p2 = if multiallelic_to_biallelic then "~{p1}.biallelic" else "~{p1}"
  String target_prefix = if gt_only then "~{p2}.GT_only" else "~{p2}"

  command <<<

#https://discuss.hail.is/t/i-get-a-negativearraysizeexception-when-loading-a-plink-file/899

export PYSPARK_SUBMIT_ARGS="pyspark-shell"

mkdir -p tmp

cat <<CODE > export_vcf.py

import logging
import hail as hl
import pandas as pd

logger = logging.getLogger('export_vcf')
logging.basicConfig(level=logging.INFO, format='%(asctime)s - %(name)s - %(levelname)-8s - %(message)s')

logger.info("Calling hl.init ...")
hl.init(tmp_dir='./tmp',
        master='local[*]',  # Use all available cores
        min_block_size=128,  # Minimum block size in MB
        quiet=True, 
        gcs_requester_pays_configuration='~{google_project_id}',
        spark_conf={
            'spark.driver.memory': '~{memory_gb}g',
            'spark.network.timeout': '800s',
            'spark.executor.heartbeatInterval': '400s'
        })

hl.default_reference(new_default_reference = "~{reference_genome}")

logger.info("Read hail matrix from ~{input_hailmatrix} ...")
mt = hl.read_matrix_table("~{input_hailmatrix}")

if "~{pass_only}" == "true":
  logger.info("Keep PASS only ...")
  mt = mt.filter_rows(mt.filters.size() == 0)

if "~{gt_only}" == "true":
  logger.info("Keep GT only ...")
  mt = mt.select_entries(mt.GT)

if "~{multiallelic_to_biallelic}" == "true":
  logger.info("Convert multi-allelic to bi-allelic ...")
  mt = hl.split_multi_hts(mt)

logger.info("Export compressed VCF to ~{target_prefix}.vcf.bgz ...")
hl.export_vcf(
    mt,
    "~{target_prefix}.vcf.bgz",
    tabix=True
)

logger.info("Export sites-only compressed VCF to ~{target_prefix}.sitesOnly.vcf.bgz ...")
rows = mt.rows()
hl.export_vcf(
    rows,
    "~{target_prefix}.sitesOnly.vcf.bgz",
    tabix=True
)

CODE

python3 export_vcf.py

  >>>

  runtime {
    docker: "~{docker}"
    preemptible: 1
    cpu: "~{cpu}"
    disks: "local-disk ~{disk_size} HDD"
    memory: "~{total_memory_gb} GiB"
  }

  output {
    File output_vcf = "~{target_prefix}.vcf.bgz"
    File output_vcf_index = "~{target_prefix}.vcf.bgz.tbi"
    File output_sitesOnly_vcf = "~{target_prefix}.sitesOnly.vcf.bgz"
    File output_sitesOnly_vcf_index = "~{target_prefix}.sitesOnly.vcf.bgz.tbi"
  }
}