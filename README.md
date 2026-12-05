# AutoGVP analysis

Each step below is a standalone WDL workflow. The numbered `T01`-`T07` workflows wrap the corresponding tasks of the full `VUMCAutoGVP.wdl` workflow, so each step can be run and tested separately. Every step has an optional `target_gcp_folder` input; when set, the main output is also copied to that folder.

## BioVU data

We start from a gene and chromosome-based sites vcf files:

- VUMCAutoGVP_T01_GetGeneLocus: Converts comma-separated gene symbols into a BED file of gene loci (`gene_bed`). Uses the GENCODE GTF (default `gencode.v49.annotation.gtf` in the workspace bucket) for offline lookup; if `gene_gtf` is unset, it queries Ensembl biomaRt instead.

- VUMCAutoGVP_T02_ExtractVcf: Extracts the variants overlapping the BED regions from an indexed input VCF with `bcftools view -R`. Outputs the filtered VCF and its index.

## AllOfUs data

We start from a gene and corresponding Hail VDS file:

- VUMCPrepareAutoGVPGene: Resolves the gene locus (`gene_symbol` plus `frank_bases` flanking bases; defaults to ATM, 5000), then subsets the AoU short-read WGS VDS (default v9) to that interval. Optional switches (all default true) keep PASS variants only, split multiallelic sites into biallelic, and keep only GT in the VCF. Outputs the filtered VDS, a dense Hail MatrixTable, a VCF and a sites-only VCF (with indices), all written to `target_gcp_folder`.

## AutoGVP

Once we get the gene sites VCF file:

- VUMCAutoGVP_T03_VEP: Annotates the VCF with Ensembl VEP 104 in offline mode against GRCh38 (reference FASTA and cache have workspace-bucket defaults; the cache can be a local folder or a tar.gz). Options include HGVS/HGVSg, canonical and pick flags, symbols, and exon/intron numbers. The VEP VCF is the input of the next three steps and of the final step.

- VUMCAutoGVP_T04_InterVar: Runs InterVar (hg38) on the VEP VCF with an ANNOVAR database (`annovar_db_folder` or `annovar_db_tar_gz`; one is required and the workflow fails otherwise). Output: `.hg38_multianno.txt.intervar`. AutoGVP parses its "InterVar: InterVar and Evidence" column into ACMG evidence counts (PVS1, PS, PM, PP, BA1, BS, BP) and the original InterVar call.

- VUMCAutoGVP_T05_AutoPVS1: Runs AutoPVS1 (D3b v2.0.0, hg38) on the VEP VCF to assess the PVS1 (null variant) criterion. The data (transcripts, domains, hotspots, ClinVar pathogenic sites, genome) come from `autopvs_data_folder` or `autopvs_data_tar_gz`, and the config file is generated at run time. AutoGVP uses the `vcf_id`, `Feature` and `criterion` columns to adjust the PVS1, PS, PM and PP evidence.

- VUMCAutoGVP_T06_AnnovarGene: Runs ANNOVAR `table_annovar.pl` on the VEP VCF with only the `refGene` gene annotation, using the `humandb` bundled in the Docker image. It uses `--vcfinput` so the `Otherinfo5/7/8` columns (original POS/REF/ALT) are kept; AutoGVP uses them to rebuild the variant ID that links the InterVar and ANNOVAR tables to the VCF. The gene annotation columns are passed through to the report.

- VUMCAutoGVP_T07_AutoGVP: Runs AutoGVP in `custom` mode on the VEP, InterVar, ANNOVAR and AutoPVS1 outputs together with the ClinVar VCF, the resolved ClinVar submissions and the ClinVar variant/submission summaries. The ClinVar call is used when one exists; otherwise the InterVar call is recalculated after the AutoPVS1 adjustment. Output: the abridged AutoGVP annotation table (`-autogvp-annotated-abridged.tsv`).
