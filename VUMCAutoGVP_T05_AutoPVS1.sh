if [ ! -d "/data/cqs/shengq2/temp" ]; then
  mkdir /data/cqs/shengq2/temp
fi

cd /data/cqs/shengq2/temp

java -Dconfig.file=/data/cqs/softwares/cqsperl/config/wdl/cromwell.local.conf \
  -jar /data/cqs/softwares/cromwell/cromwell-90.jar \
  run /nobackup/h_cqs/shengq2/program/aou_workflow/VUMCAutoGVP_T05_AutoPVS1.wdl \
  -i /nobackup/h_cqs/shengq2/program/aou_workflow/VUMCAutoGVP_T05_AutoPVS1.inputs.json \
  --options /data/cqs/softwares/cqsperl/config/wdl/cromwell.options.json
