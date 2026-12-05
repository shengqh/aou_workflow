version 1.0

## Copyright Vanderbilt Health, 2026
##
## VUMC AoU VDS to Dense Hail MatrixTable Conversion Workflow
##
## This workflow reads an All of Us short-read WGS Hail VDS, optionally
## filters to PASS variants, converts local genotype calls (LGT/LA) to
## standard GT, optionally splits multi-allelic variants to bi-allelic,
## and writes a dense Hail MatrixTable to GCS.
## Developed by VUMC Biostatistics for scalable population genetics analysis.
## Author: Quanhu Sheng (quanhu.sheng.1@vumc.org)
##
## ### Workflow Purpose:
## Transform AoU short-read WGS variants stored in Hail VDS format into
## a dense Hail MatrixTable for downstream Hail-based analyses.
##
## ### Workflow Steps:
## 1. **Read VDS**: Load the input AoU VDS.
## 2. **PASS Filtering (Optional)**: Keep only variants with empty filters.
## 3. **LGT to GT Conversion**: Convert local genotype calls (LGT/LA) to GT.
## 4. **Densify VDS**: Convert sparse variant data to a dense MatrixTable.
## 5. **Split Multi-allelic (Optional)**: Convert to bi-allelic representation.
## 6. **Dense Matrix Export**: Write the final MatrixTable to the specified output path.
##
## ### Inputs:
## - google_project_id: GCP project used for requester-pays access to the data.
## - input_vds: Path to the input AoU short-read WGS VDS.
## - reference_genome: Reference genome version for Hail. Default is "GRCh38".
## - pass_only: Whether to retain only PASS variants. Default is true.
## - multiallelic_to_biallelic: Whether to split multi-allelic variants. Default is true.
## - output_prefix: Optional prefix for the output Hail MatrixTable path (default: "ATM_AoU").
## - target_gcp_folder: GCP folder path to write output files.
##
## ### Outputs:
## - output_hailmatrix: GCS path to the output Hail MatrixTable.

workflow VUMCVDSToHailMatrix {
  input {
    String google_project_id = "wb-buoyant-papaya-2527"

    String input_vds = "gs://workspace-bucket-wb-buoyant-papaya-2527/00_ATM_variants_data/ATM_AoU.interval_variants.vds"
    
    String reference_genome = "GRCh38"

    Boolean pass_only = true
    Boolean multiallelic_to_biallelic = true

    String? output_prefix = "ATM_AoU"

    String target_gcp_folder = "gs://workspace-bucket-wb-buoyant-papaya-2527/00_ATM_variants_data/"
  }

  call VDS_to_HailMatrix {
    input:
      google_project_id = google_project_id,
      input_vds = input_vds,
      reference_genome = reference_genome,
      pass_only = pass_only,
      multiallelic_to_biallelic = multiallelic_to_biallelic,
      output_prefix = output_prefix,
      target_gcp_folder = target_gcp_folder
  }

  output {
    String output_hailmatrix = VDS_to_HailMatrix.output_hailmatrix
  }
}

task VDS_to_HailMatrix {
  input {
    String google_project_id
    String input_vds
    String reference_genome

    Boolean pass_only
    Boolean multiallelic_to_biallelic

    String? output_prefix
    String target_gcp_folder

    String docker = "hailgenetics/hail:0.2.138-py3.13"
    Int cpu = 4
    Int memory_gb = 20
    Int disk_size = 20
  }

  Int total_memory_gb = memory_gb + 2

  String p1 = if defined(output_prefix) then output_prefix else sub(basename("~{input_vds}"), ".vds", "")
  String p2 = if pass_only then "~{p1}.pass" else "~{p1}"
  String target_hailmatrix = if multiallelic_to_biallelic then "~{p2}.biallelic.mt" else "~{p2}.mt"

  String gcs_output_dir = sub("~{target_gcp_folder}", "/+$", "")
  String gcs_output_path = gcs_output_dir + "/" + target_hailmatrix

  command <<<

#https://discuss.hail.is/t/i-get-a-negativearraysizeexception-when-loading-a-plink-file/899

export PYSPARK_SUBMIT_ARGS="pyspark-shell"

mkdir -p tmp

cat <<CODE > vds_to_hail_matrix.py

import logging
import hail as hl

logger = logging.getLogger('vds_to_hail_matrix')
logging.basicConfig(level=logging.INFO, format='%(asctime)s - %(name)s - %(levelname)-8s - %(message)s')

logger.info("Calling hl.init ...")
hl.init(tmp_dir='./tmp',
        master='local[*]',  # Use all available cores
        min_block_size=128,  # Minimum block size in MB
        gcs_requester_pays_configuration='~{google_project_id}',
        quiet=True,
        spark_conf={
            'spark.driver.memory': '~{memory_gb}g',
            'spark.network.timeout': '800s',
            'spark.executor.heartbeatInterval': '400s'
        })

hl.default_reference(new_default_reference = "~{reference_genome}")

logger.info("Read vds from ~{input_vds} ...")
vds = hl.vds.read_vds("~{input_vds}")

mt = vds.variant_data

if "~{pass_only}" == "true":
  logger.info("Filtering PASS variants ...")
  mt = mt.filter_rows(hl.len(mt.filters) == 0)

logger.info("Converting LGT to GT ...")
mt = mt.annotate_entries(GT=hl.vds.lgt_to_gt(mt.LGT, mt.LA))

logger.info("Converting VDS to dense MatrixTable ...")
vds_transformed = hl.vds.VariantDataset(vds.reference_data, mt)
mt_dense = hl.vds.to_dense_mt(vds_transformed)

if "~{multiallelic_to_biallelic}" == "true":
  logger.info("Converting multi-allelic to bi-allelic ...")
  mt_dense = hl.split_multi_hts(mt_dense)

logger.info("Writing MatrixTable to ~{gcs_output_path} ...")
mt_dense.write("~{gcs_output_path}", overwrite=True)

logger.info("Done.")

CODE

python3 vds_to_hail_matrix.py

>>>

  runtime {
    docker: "~{docker}"
    preemptible: 1
    cpu: "~{cpu}"
    disks: "local-disk ~{disk_size} HDD"
    memory: "~{total_memory_gb} GiB"
  }
  output {
    String output_hailmatrix = "~{gcs_output_path}"
  }
}
