version 1.0

## Copyright Vanderbilt Health, 2026
##
## VUMC AoU VAT-to-Hail Matrix Workflow
##
## This workflow prepares AoU short-read WGS variant records by reading a VAT
## TSV file, indexing records by contig and gene symbol, and writing the result
## as a Hail matrix table to a target GCS folder.
## Developed by VUMC Biostatistics for population genetics analysis.
## Author: Quanhu Sheng (quanhu.sheng.1@vumc.org)
##
## ### Workflow Purpose:
## AoU VAT records are imported and keyed by contig and gene symbol for
## downstream Hail-based genomic analysis and data delivery.
##
## ### Workflow Steps:
## 1. **VATToHailMatrix**: Loads the input AoU VAT TSV, keys the records by contig and
##    gene symbol, and writes the result as a Hail matrix table to the target GCS folder.
##
## ### Inputs:
## - google_project_id: GCP project used for requester-pays access to source data.
## - input_vat: Path to the input AoU VAT TSV file. Defaults to the AoU v9 VAT.
## - reference_genome: Reference genome version for Hail. Default is "GRCh38".
## - output_prefix: Prefix used for the output Hail matrix table. Default is "vat_essential".
## - target_gcp_folder: GCP folder path to write the output Hail matrix table.
##
## ### Outputs:
## - output_hail_matrix: Path to the generated Hail matrix table in the target
##   GCS folder.

workflow VUMCVATToHailMatrix {
  input {
    String google_project_id = "wb-buoyant-papaya-2527"

    String input_vat = "gs://vwb-aou-datasets-controlled/v9/wgs/short_read/snpindel/aux/vat/vat_complete.bgz.tsv.gz"
    
    String reference_genome = "GRCh38"

    String output_prefix = "vat_essential"

    String target_gcp_folder = "gs://workspace-bucket-wb-buoyant-papaya-2527/all_of_us_genomics_data/"
  }

  call VATToHailMatrix {
    input:
      google_project_id = google_project_id,
      input_vat = input_vat,
      reference_genome = reference_genome,
      output_prefix = output_prefix,
      target_gcp_folder = target_gcp_folder
  }

  output {
    String output_hail_matrix = VATToHailMatrix.output_hail_matrix
  }
}

task VATToHailMatrix {
  input {
    String input_vat
    String output_prefix
    String google_project_id
    String reference_genome
    String target_gcp_folder

    String docker = "hailgenetics/hail:0.2.138-py3.13"
    Int cpu = 4
    Int memory_gb = 20
    Int disk_size = 20
  }

  Int total_memory_gb = memory_gb + 2

  String gcs_output_dir = sub(target_gcp_folder, "/+$", "")

  String new_file = "~{gcs_output_dir}/~{output_prefix}.ht"

  command <<<

#https://discuss.hail.is/t/i-get-a-negativearraysizeexception-when-loading-a-plink-file/899

export PYSPARK_SUBMIT_ARGS="pyspark-shell"

mkdir -p tmp

cat <<CODE > VATToHailMatrix.py

import logging
import hail as hl

logger = logging.getLogger('Vat2HailMatrix')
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

logger.info("Read VAT from ~{input_vat} ...")
vat_table = hl.import_table("~{input_vat}", force=True, quote='"', delimiter="\t", force_bgz=True)

logger.info("Keep essential columns ...")
vat_new=vat_table.select('vid', 'contig', 'position', 'ref_allele', 'alt_allele', 'gene_symbol', 'dbsnp_rsid')

logger.info("Build index by gene symbol and contig ...")
vat_table = vat_table.key_by('contig', 'gene_symbol', 'dbsnp_rsid')

logger.info("Write Hail matrix ...")
vat_table.write("~{new_file}", overwrite=True)

logger.info("Hail matrix written to ~{new_file}")

CODE

python3 VATToHailMatrix.py

  >>>

  runtime {
    docker: "~{docker}"
    preemptible: 0
    cpu: "~{cpu}"
    disks: "local-disk ~{disk_size} HDD"
    memory: "~{total_memory_gb} GiB"
  }

  output {
    String output_hail_matrix = new_file
  }
}