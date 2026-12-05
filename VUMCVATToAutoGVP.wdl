version 1.0

## Copyright Vanderbilt Health, 2026
##
## VUMC AutoGVP AoU VAT-to-VCF Workflow
##
## This workflow prepares AoU short-read WGS variant records for AutoGVP by
## reading a VAT TSV file, filtering entries for a target gene symbol, and
## exporting the selected variants as a VCF file for downstream analysis and
## delivery to a target GCS folder.
## Developed by VUMC Biostatistics for population genetics analysis.
## Author: Quanhu Sheng (quanhu.sheng.1@vumc.org)
##
## ### Workflow Purpose:
## AoU VAT records are filtered for a specified gene and converted into a
## VCF-ready variant list for AutoGVP downstream analysis and data delivery.
##
## ### Workflow Steps:
## 1. **Read VAT**: Loads the input AoU VAT TSV and parses variant records.
## 2. **Filter by Gene Symbol**: Retains only records matching the target
##    interest gene symbol.
## 3. **VCF Export**: Writes the selected variants in VCF format.
## 4. **Result Copy**: Copies the generated VCF to the target GCS folder.
##
## ### Inputs:
## - google_project_id: GCP project used for requester-pays access to source data.
## - input_vat: Path to the input AoU VAT TSV file.
## - interest_gene_symbol: Gene symbol used to filter the VAT records.
## - reference_genome: Reference genome version for Hail. Default is "GRCh38".
## - output_prefix: Prefix used for the output VCF file.
## - target_gcp_folder: GCP folder path to write the output VCF.
##
## ### Outputs:
## - output_vcf: Path to the generated VCF file in the target GCS folder.

import "GcpUtils.wdl" as GcpUtils

workflow VUMCVATToAutoGVP {
  input {
    String google_project_id = "wb-buoyant-papaya-2527"

    String input_vat = "gs://vwb-aou-datasets-controlled/v9/wgs/short_read/snpindel/aux/vat/vat_complete.bgz.tsv.gz"

    String interest_gene_symbol = "ATM"
    
    String reference_genome = "GRCh38"

    String output_prefix = "AoU_ATM"

    String target_gcp_folder = "gs://workspace-bucket-wb-buoyant-papaya-2527/02_ATM_variants_data/"
  }

  call Vat2Vcf {
    input:
      google_project_id = google_project_id,
      input_vat = input_vat,
      interest_gene_symbol = interest_gene_symbol,
      reference_genome = reference_genome,
      output_prefix = output_prefix
  }

  call GcpUtils.MoveOrCopyOneFile as CopyFile {
    input:
      source_file = Vat2Vcf.output_vcf,
      is_move_file = false,
      target_gcp_folder = target_gcp_folder
  }

  output {
    File output_vcf = select_first([CopyFile.output_file, Vat2Vcf.output_vcf])
  }
}

task Vat2Vcf {
  input {
    String input_vat
    String interest_gene_symbol
    String output_prefix
    String google_project_id
    String reference_genome

    String docker = "hailgenetics/hail:0.2.138-py3.13"
    Int cpu = 4
    Int memory_gb = 20
    Int disk_size = 20
  }

  Int total_memory_gb = memory_gb + 2

  command <<<

#https://discuss.hail.is/t/i-get-a-negativearraysizeexception-when-loading-a-plink-file/899

export PYSPARK_SUBMIT_ARGS="pyspark-shell"

mkdir -p tmp

cat <<CODE > Vat2Vcf.py

import logging
import hail as hl

logger = logging.getLogger('Vat2Vcf')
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

logger.info("Filter by gene symbol ...")
vat_new = vat_table.filter(vat_table["gene_symbol"]=="~{interest_gene_symbol}")

vat_new=vat_new.select('vid', 'contig','position', 'ref_allele', 'alt_allele')

n = vat_new.count()
logger.info(f"Found {n} variants for ~{interest_gene_symbol}")

logger.info("Write VCF ...")
with open("~{output_prefix}.sites.vcf", "w") as f:
  f.write("##fileformat=VCFv4.2\n")
  f.write("##source=AoU_VAT\n")
  f.write("##reference=~{reference_genome}\n")
  f.write("#CHROM\tPOS\tID\tREF\tALT\tQUAL\tFILTER\tINFO\n")
  for row in vat_new.collect():
    f.write(f"{row.contig}\t{row.position}\t{row.vid}\t{row.ref_allele}\t{row.alt_allele}\t.\tPASS\t.\n")

CODE

python3 Vat2Vcf.py

  >>>

  runtime {
    docker: "~{docker}"
    preemptible: 0
    cpu: "~{cpu}"
    disks: "local-disk ~{disk_size} HDD"
    memory: "~{total_memory_gb} GiB"
  }

  output {
    File output_vcf = "~{output_prefix}.sites.vcf"
  }
}