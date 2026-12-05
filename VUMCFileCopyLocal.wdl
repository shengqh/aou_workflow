version 1.0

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
