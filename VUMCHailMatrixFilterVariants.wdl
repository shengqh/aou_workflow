version 1.0

## Copyright Vanderbilt Health, 2026
##
## VUMC AoU Hail MatrixTable Variant Filtering Workflow
##
## This workflow filters variants from a Hail MatrixTable based on a provided
## variant list and writes the filtered MatrixTable to GCS.
## Developed by VUMC Biostatistics for population genetics analysis.
## Author: Quanhu Sheng (quanhu.sheng.1@vumc.org)
##
## ### Workflow Purpose:
## AoU short-read WGS variants in Hail MatrixTable format are filtered using a
## variant list file for targeted downstream Hail-based analyses.
##
## ### Workflow Steps:
## 1. **Read MatrixTable**: Reads the input AoU Hail MatrixTable.
## 2. **Load Variant List**: Parses the input variant list TSV file with variant coordinates.
## 3. **Filter Variants**: Filters MatrixTable rows to include only variants in the
##    provided list and writes the filtered result to the specified output path.
##
## ### Inputs:
## - google_project_id: GCP project used for requester-pays access to the data.
## - input_hailmatrix_path: Path to the input Hail MatrixTable.
## - input_variants_tsv: Variant list TSV file with variant coordinates.
## - reference_genome: Reference genome version for Hail. Default is "GRCh38".
## - output_prefix: Prefix for the output filtered Hail MatrixTable path.
## - target_gcp_folder: GCP folder path to write output files.
##
## ### Outputs:
## - hail_gcs_path: GCS path to the filtered output Hail MatrixTable.

workflow VUMCHailMatrixFilterVariants {
  input {
    String google_project_id = "wb-buoyant-papaya-2527"

    String input_hailmatrix_path = "gs://workspace-bucket-wb-buoyant-papaya-2527/00_ATM_variants_data/ATM_AoU.mt"

    File input_variants_tsv = "gs://workspace-bucket-wb-buoyant-papaya-2527/GeneInfo_ATM/ATM_variants_with_PLP_by_AutoGVP_AoU.txt"
    
    String reference_genome = "GRCh38"

    String output_prefix = "ATM_AoU.variants_with_PLP_by_AutoGVP"

    String target_gcp_folder = "gs://workspace-bucket-wb-buoyant-papaya-2527/00_ATM_variants_data/"
  }

  call HailMatrixFilterVariants {
    input:
      google_project_id = google_project_id,
      input_hailmatrix_path = input_hailmatrix_path,
      input_variants_tsv = input_variants_tsv,
      reference_genome = reference_genome,
      output_prefix = output_prefix,
      target_gcp_folder = target_gcp_folder
  }

  output {
    String hail_gcs_path = HailMatrixFilterVariants.hail_gcs_path
  }
}

task HailMatrixFilterVariants {
  input {
    String google_project_id
    String input_hailmatrix_path
    File input_variants_tsv
    String reference_genome
    String output_prefix
    String target_gcp_folder

    String docker = "hailgenetics/hail:0.2.138-py3.13"
    Int cpu = 4
    Int memory_gb = 20
    Int disk_size = 20
  }

  Int total_memory_gb = memory_gb + 2

  String gcs_output_dir = sub("~{target_gcp_folder}", "/+$", "")
  String gcs_output_path = gcs_output_dir + "/" + output_prefix + ".mt"

  command <<<

#https://discuss.hail.is/t/i-get-a-negativearraysizeexception-when-loading-a-plink-file/899

export PYSPARK_SUBMIT_ARGS="pyspark-shell"

mkdir -p tmp

cat <<CODE > hail_filter_variants.py

import logging
import hail as hl
import pandas as pd

logger = logging.getLogger('hail_filter_variants')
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

logger.info("Read hail matrix from ~{input_hailmatrix_path} ...")
mt = hl.read_matrix_table("~{input_hailmatrix_path}")

logger.info("Filtering variants from ~{input_variants_tsv} ...")
df = pd.read_csv(
    "~{input_variants_tsv}",
    sep="\t"
)
df=df[['chr', 'start', 'ref', 'alt']]

logger.info(f"There are {df.shape[0]} variants in the input file.")

# Although it should not happen, let's make sure both ref/alt and alt/ref are covered.
# Original
df1 = df.copy()

# Flipped
df2 = df.copy()
df2[['ref', 'alt']] = df2[['alt', 'ref']]

# Combine
df_combined = pd.concat([df1, df2], ignore_index=True)

# Remove duplicates (optional)
df_combined = df_combined.drop_duplicates(
    subset=['chr', 'start', 'ref', 'alt']
)

# Sort by position
df_combined = df_combined.sort_values(
    by=['chr', 'start', 'ref', 'alt']
).reset_index(drop=True)

print(df_combined.shape)
df_combined.head()

ht = hl.Table.from_pandas(df_combined)

ht = ht.annotate(
    locus=hl.locus(ht.chr, ht.start),
    alleles=[ht.ref, ht.alt]
).key_by('locus', 'alleles')

logger.info(f"There are {ht.count()} variants in the filtered table.")
mt = mt.semi_join_rows(ht)

logger.info("Writing MatrixTable to ~{gcs_output_path} ...")
mt.write("~{gcs_output_path}", overwrite=True)

logger.info("Done.")

CODE

python3 hail_filter_variants.py

>>>

  runtime {
    docker: "~{docker}"
    preemptible: 1
    cpu: "~{cpu}"
    disks: "local-disk ~{disk_size} HDD"
    memory: "~{total_memory_gb} GiB"
  }
  output {
    String hail_gcs_path = "~{gcs_output_path}"
  }
}
