version 1.0

## Copyright Vanderbilt Health, 2026
##
## VUMC AoU VDS Interval Filter Workflow
##
## This workflow filters an AoU short-read WGS Hail VDS by a genomic interval
## and writes the filtered result to GCS.
## Developed by VUMC Biostatistics for population genetics analysis.
## Author: Quanhu Sheng (quanhu.sheng.1@vumc.org)
##
## ### Workflow Purpose:
## AoU short-read WGS variants in Hail VDS format are filtered to a target genomic interval
## and written to GCS for downstream Hail-based analyses.
##
## ### Workflow Steps:
## 1. **FilterVDS**: Reads the input AoU VDS and filters to the specified interval.
## 2. **VDS Write**: Writes the filtered VDS to the specified GCS output path.
##
## ### Inputs:
## - google_project_id: GCP project used for requester-pays access to the AoU data.
## - input_vds: Path to the input AoU short-read WGS VDS. Defaults to the AoU v9 VDS.
## - reference_genome: Reference genome version for Hail. Default is "GRCh38".
## - interval: Genomic interval used to filter the VDS (e.g., "chr11:108217482-108374103").
## - output_prefix: Prefix for the output VDS filename.
## - target_gcp_folder: GCP folder path to write output files.
##
## ### Outputs:
## - output_vds: GCS path to the filtered VDS.
##
## ### Notes:
## - PASS variants are not filtered here, because PASS filtering must be applied to the
##   variant data and the VDS reconstructed; use VUMCVDSToHailMatrix for PASS-only filtering.

workflow VUMCVDSFilterByInterval {
  input {
    String google_project_id = "wb-buoyant-papaya-2527"

    String input_vds = "gs://vwb-aou-datasets-controlled/v9/wgs/short_read/snpindel/vds/hail.vds"
    
    String reference_genome = "GRCh38"

    String interval = "chr11:108217482-108374103"

    String output_prefix = "ATM_AoU"

    String target_gcp_folder = "gs://workspace-bucket-wb-buoyant-papaya-2527/00_ATM_variants_data/"
  }

  call FilterVDS {
    input:
      google_project_id = google_project_id,
      input_vds = input_vds,
      reference_genome = reference_genome,
      interval = interval,
      output_prefix = output_prefix,
      target_gcp_folder = target_gcp_folder
  }

  output {
    String output_vds = FilterVDS.output_vds
  }
}

# Since filtering PASS has to be on variant_data and then need to reconstruct vds, 
# we will not filter PASS variants here.
task FilterVDS {
  input {
    String google_project_id
    String input_vds
    String reference_genome
    String interval
    String output_prefix
    String target_gcp_folder

    String docker = "hailgenetics/hail:0.2.138-py3.13"
    Int cpu = 4
    Int memory_gb = 20
    Int disk_size = 20
  }

  Int total_memory_gb = memory_gb + 2

  String interval_name = sub(
    sub(interval, ":", "_"),
    "-", "_"
  )

  String gcs_output_dir = sub("~{target_gcp_folder}", "/+$", "")
  String gcs_output_path = gcs_output_dir + "/~{output_prefix}.~{interval_name}.vds"

  command <<<

#https://discuss.hail.is/t/i-get-a-negativearraysizeexception-when-loading-a-plink-file/899

export PYSPARK_SUBMIT_ARGS="pyspark-shell"

mkdir -p tmp

cat <<CODE > filter_vds.py

import logging
import hail as hl

logger = logging.getLogger('vds_interval')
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

parsed = [hl.parse_locus_interval("~{interval}")]

logger.info("Filtering vds by interval ~{interval} ...")
vds_interval = hl.vds.filter_intervals(vds, parsed)

logger.info(
    "Filtered variants: %d",
    vds_interval.variant_data.count_rows()
)

logger.info("Writing filtered VDS to ~{gcs_output_path} ...")
vds_interval.write("~{gcs_output_path}", overwrite=True)

logger.info("Done.")

CODE

python3 filter_vds.py

>>>

  runtime {
    docker: "~{docker}"
    preemptible: 1
    cpu: "~{cpu}"
    disks: "local-disk ~{disk_size} HDD"
    memory: "~{total_memory_gb} GiB"
  }
  output {
    String output_vds = "~{gcs_output_path}"
  }
}
