version 1.0

## Copyright Vanderbilt Health, 2026
##
## VUMC AutoGVP Get Gene Locus Sub-workflow
##
## This workflow retrieves genomic coordinates for specified gene symbols.
## Developed by VUMC Biostatistics for clinical variant interpretation (AutoGVP step 1).
## Author: Quanhu Sheng (quanhu.sheng.1@vumc.org)
##
## ### Workflow Purpose:
## Given one or more gene symbols (comma-separated), this workflow produces a BED file
## of gene loci. The BED file is used to extract gene-region variants from the input VCFs
## in the next step. It is a standalone wrapper of the GetGeneLocus tasks of VUMCAutoGVP.
##
## ### Workflow Steps:
## 1. **GetGeneLocusGTF**: Look up gene coordinates in a local GENCODE/Ensembl GTF file
##    (stable, offline). Runs when gene_gtf is defined (the default).
## 2. **GetGeneLocusBiomart (Optional)**: Query Ensembl biomaRt for gene coordinates
##    (network-dependent). Runs only when gene_gtf is not defined.
## 3. **CopyFile (Optional)**: Copy the BED file to GCP if target_gcp_folder is provided.
##
## ### Inputs:
## - gene_symbols: Comma-separated gene symbols (e.g., "BRCA1,BRCA2").
## - gene_gtf: Optional GENCODE/Ensembl GTF file for local parsing. Defaults to GENCODE v49 in the workspace bucket.
## - target_gcp_folder: Optional Google Cloud Storage folder path for copying results.
##
## ### Outputs:
## - gene_bed: BED file with gene locus coordinates.
##
## ### Notes:
## - No flanking bases are added; the gene boundaries are used as they are.

import "VUMCAutoGVP.wdl" as AutoGVP
import "GcpUtils.wdl" as GcpUtils

workflow VUMCAutoGVP_T01_GetGeneLocus {
  input {
    String gene_symbols

    #"gs://vangard-workflow-result/autogvp/gencode.v49.annotation.gtf" for BioVU
    File? gene_gtf = "gs://workspace-bucket-wb-buoyant-papaya-2527/autogvp/gencode.v49.annotation.gtf"

    String? target_gcp_folder = "gs://workspace-bucket-wb-buoyant-papaya-2527/AutoGVP_output/"
  }

  if (defined(gene_gtf)) {
    call AutoGVP.GetGeneLocusGTF {
      input:
        gene_symbols = gene_symbols,
        gene_gtf = select_first([gene_gtf])
    }
  }

  if (!defined(gene_gtf)) {
    call AutoGVP.GetGeneLocusBiomart {
      input:
        gene_symbols = gene_symbols
    }
  }

  File gene_bed_result = select_first([GetGeneLocusGTF.gene_bed, GetGeneLocusBiomart.gene_bed])

  if(defined(target_gcp_folder)){
    call GcpUtils.MoveOrCopyOneFile as CopyFile {
      input:
        source_file = gene_bed_result,
        is_move_file = false,
        target_gcp_folder = select_first([target_gcp_folder])
    }
  }

  output {
    File gene_bed = select_first([CopyFile.output_file, gene_bed_result])
  }
}
