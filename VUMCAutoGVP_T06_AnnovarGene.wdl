version 1.0

## Copyright Vanderbilt Health, 2026
##
## VUMC AutoGVP ANNOVAR Gene Annotation Sub-workflow
##
## This workflow runs ANNOVAR to add refGene gene annotation to a VEP-annotated VCF.
## Developed by VUMC Biostatistics for clinical variant interpretation (AutoGVP step 6).
## Author: Quanhu Sheng (quanhu.sheng.1@vumc.org)
##
## ### Workflow Purpose:
## Given a VEP-annotated VCF, this workflow runs ANNOVAR table_annovar.pl (hg38) with the
## refGene protocol and --vcfinput. The original VCF columns are kept as Otherinfo columns;
## AutoGVP uses Otherinfo5/7/8 (original POS/REF/ALT) to rebuild the variant ID that links
## the InterVar and ANNOVAR tables to the VCF. The gene annotation columns are passed
## through to the final report.
##
## ### Workflow Steps:
## 1. **Annovar**: Run ANNOVAR with the refGene annotation on the VEP VCF.
## 2. **CopyFile (Optional)**: Copy the ANNOVAR file to GCP if target_gcp_folder is provided.
##
## ### Inputs:
## - input_vcf: VEP-annotated VCF file.
## - target_prefix: Prefix for the output ANNOVAR results.
## - target_gcp_folder: Optional Google Cloud Storage folder path for copying results.
##
## ### Outputs:
## - annovar_file: ANNOVAR annotation results file (.hg38_multianno.txt).
##
## ### Notes:
## - No gnomAD annotation is run in this workflow; the ANNOVAR database is the humandb bundled with the tool.

import "GcpUtils.wdl" as GcpUtils

workflow VUMCAutoGVP_T06_AnnovarGene {
  input {
    File input_vcf

    String target_prefix

    String? target_gcp_folder
  }

  call Annovar {
    input:
      input_vcf = input_vcf,
      target_prefix = target_prefix
  }

  if(defined(target_gcp_folder)){
    call GcpUtils.MoveOrCopyOneFile as CopyFile {
      input:
        source_file = Annovar.annovar_file,
        is_move_file = false,
        target_gcp_folder = select_first([target_gcp_folder])
    }
  }

  output {
    File annovar_file = select_first([CopyFile.output_file, Annovar.annovar_file])
  }
}

task Annovar {
  input {
    File input_vcf

    String target_prefix

    String? buildver = "hg38"

    Int memory_gb = 10
    Int cpu = 1
    Int extra_disk_space = 5 #since we will delete the annova db after uncompress, the space should be enough.

    String docker = "shengqh/annovar:20241117"
    Float vcf_disk_size_factor = 1 #since we will delete the annova db after uncompress, the space should be enough.
  }

  Int disk_size = ceil(size([input_vcf], "GB") * vcf_disk_size_factor) + extra_disk_space

  command <<<

echo "use default /opt/annovar/humandb"

# --vcfinput keeps the original VCF columns in the output as Otherinfo4-N
# (Otherinfo5/7/8 = original POS/REF/ALT), which AutoGVP uses to rebuild vcf_id.
table_annovar.pl ~{input_vcf} /opt/annovar/humandb -buildver ~{buildver} -protocol refGene -operation g --vcfinput --remove --outfile ~{target_prefix}.annovar

rm -f ~{target_prefix}.annovar.~{buildver}_multianno.vcf ~{target_prefix}.annovar.avinput

>>>

  runtime {
    docker: docker
    preemptible: 1
    cpu: cpu
    disks: "local-disk " + disk_size + " SSD"
    memory: memory_gb + " GiB"
  }
  output {
    File annovar_file = "~{target_prefix}.annovar.~{buildver}_multianno.txt"
  }
}
