version 1.0

## Copyright Vanderbilt Health, 2026
##
## VUMC File Copy to GCS Workflow
##
## This workflow copies up to nine files to a Google Cloud Storage folder.
## In AllOfUs, using gsutil copy the file to workspace bucket will fail by permission.
## The only way is localize the file to node and then copy to the workspace bucket.
## Developed by VUMC Biostatistics for data delivery.
## Author: Quanhu Sheng (quanhu.sheng.1@vumc.org)
##
## ### Workflow Purpose:
## Files available to the workflow (for example, local or workspace files) are copied
## into a single GCS folder in one step, so results can be delivered without
## running an analysis workflow.
##
## ### Workflow Steps:
## 1. **CopyFile**: Copies all provided files to the target GCS folder with gsutil.
##
## ### Inputs:
## - source_file1: First file to copy (required).
## - source_file2 to source_file9: Optional additional files to copy.
## - target_gcp_folder: GCS folder path to copy the files into.
##
## ### Outputs:
## - None. The files are copied to target_gcp_folder as a side effect.

workflow VUMCFileCopyLocal {
  input {

    File source_file1
    File? source_file2
    File? source_file3
    File? source_file4
    File? source_file5
    File? source_file6
    File? source_file7
    File? source_file8
    File? source_file9
    
    String target_gcp_folder
  }

  call CopyFile {
    input:
      source_file1 = source_file1,
      source_file2 = source_file2,
      source_file3 = source_file3,
      source_file4 = source_file4,
      source_file5 = source_file5,
      source_file6 = source_file6,
      source_file7 = source_file7,
      source_file8 = source_file8,
      source_file9 = source_file9,

      target_gcp_folder = target_gcp_folder
  }
}

task CopyFile {
  input {

    File source_file1
    File? source_file2
    File? source_file3
    File? source_file4
    File? source_file5
    File? source_file6
    File? source_file7
    File? source_file8
    File? source_file9
    
    String target_gcp_folder
  }

  Int disk_size = ceil(size([source_file1, source_file2, source_file3, source_file4, source_file5, source_file6, source_file7, source_file8, source_file9], "GB")) + 2
  String gcs_output_dir = sub(target_gcp_folder, "/+$", "")

  command <<<

set -e

gsutil -m cp ~{source_file1} ~{source_file2} ~{source_file3} ~{source_file4} ~{source_file5} ~{source_file6} ~{source_file7} ~{source_file8} ~{source_file9} ~{gcs_output_dir}/

>>>

  runtime {
    docker: "google/cloud-sdk"
    preemptible: 1
    disks: "local-disk " + disk_size + " HDD"
    memory: "2 GiB"
  }
}
