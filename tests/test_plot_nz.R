# Run from the repository root with Rscript tests/test_plot_nz.R.

local({
  directory<-tempfile("plot-nz-tests-")
  dir.create(directory)
  on.exit(unlink(directory,recursive=TRUE))
  rscript<-file.path(R.home("bin"),"Rscript")
  block<-file.path(directory,"storage","block")
  runtime<-file.path(directory,"scripts")
  for (folder in c(file.path(block,"nz"),file.path(block,"nz_truth"),runtime)) {
    dir.create(folder,recursive=TRUE)
  }
  file.copy("scripts/plot_nz.R",runtime)
  binstrings<-c("_ZB0p1t0p3","_ZB0p3t0p7")
  z<-seq(0,2,length.out=201)
  for (bin in 1:2) {
    density<-dnorm(z,mean=bin*0.4,sd=0.15)
    nz<-data.frame(binstart=z,density=density/sum(density))
    saveRDS(nz,file.path(block,"nz",paste0("nz",binstrings[bin],".rds")))
    saveRDS(nz,file.path(block,"nz_truth",paste0("truth",binstrings[bin],".rds")))
  }
  input<-list.files(file.path(block,"nz"),full.names=TRUE)
  truth<-list.files(file.path(block,"nz_truth"),full.names=TRUE)
  script<-file.path(runtime,"plot_nz.R")
  log<-file.path(directory,"run.log")
  original_output<-file.path(block,"nz_Nz.png")
  explicit_output<-file.path(directory,"explicit figure.png")
  bytes<-function(file) readBin(file,"raw",n=file.size(file))
  check_png<-function(file) {
    stopifnot(file.exists(file),file.size(file)>1000,
              identical(as.integer(readBin(file,"raw",n=8)),
                        c(137L,80L,78L,71L,13L,10L,26L,10L)))
  }
  run_r<-function(arguments) {
    status<-system2(rscript,c("--vanilla",shQuote(script),shQuote(arguments)),
                    stdout=log,stderr=log)
    if (status!=0) stop(paste(readLines(log,warn=FALSE),collapse="\n"))
  }
  for (truth_files in list("",paste(truth,collapse=" "))) {
    arguments<-c("-i",input,"--truth",truth_files,"--binstrings",binstrings)
    run_r(arguments)
    check_png(original_output)
    expected<-bytes(original_output)
    run_r(c(arguments,"--output",explicit_output))
    check_png(explicit_output)
    stopifnot(identical(bytes(explicit_output),expected))
  }
  status<-system2(rscript,c("--vanilla",shQuote(script),"--output"),
                  stdout=log,stderr=log)
  stopifnot(status!=0,any(grepl("--output requires a filename",readLines(log),fixed=TRUE)))

  block_file<-file.path(directory,"block.txt")
  publication<-file.path(directory,"publication.txt")
  head<-file.path(block,"head.txt")
  writeLines("HEAD: unchanged.cat",head)
  nz_names<-basename(input)
  writeLines(c(paste0("nz={",paste(nz_names,collapse=","),"}"),
               paste0("nz_truth={",paste(basename(truth),collapse=","),"}")),block_file)
  source<-paste(readLines("scripts/plot_nz.sh"),collapse="\n")
  replacements<-c(RUNROOT=directory,STORAGEPATH="storage",DATABLOCK="block",
                   SCRIPTPATH="scripts","BV:TOMOLIMS"="0.1 0.3 0.7")
  wrapper<-file.path(directory,"wrapper.sh")
  helpers<-c(
    paste0("BLOCK_FILE=",shQuote(block_file)),
    paste0("PUBLICATION=",shQuote(publication)),
    '_message() { printf "%b" "$1"; }',
    '_read_datablock() { grep "^${1}=" "$BLOCK_FILE" || true; }',
    '_blockentry_to_filelist() { local term=${1##*=}; term=${term//\\{/}; term=${term//\\}/}; echo "${term//,/ }"; }',
    '_write_datablock() { printf "%s=%s\\n" "$1" "$2" >> "$PUBLICATION"; }'
  )
  run_wrapper<-function(program=rscript,input_block="nz",failure=NULL) {
    code<-source
    substitutions<-c(replacements,P_RSCRIPT=shQuote(program),"BV:NZ_PLOTBLOCK"=input_block)
    for (key in names(substitutions)) {
      code<-gsub(paste0("@",key,"@"),substitutions[[key]],code,fixed=TRUE)
    }
    writeLines(c(helpers,code),wrapper)
    if (file.exists(publication)) unlink(publication)
    status<-system2("bash",shQuote(wrapper),stdout=log,stderr=log)
    if (is.null(failure)) {
      if (status!=0) stop(paste(readLines(log,warn=FALSE),collapse="\n"))
      check_png(file.path(block,paste0("nz_plots_",input_block),"Nz.png"))
      stopifnot(identical(readLines(publication),paste0("nz_plots_",input_block,"=Nz.png")))
    } else {
      stopifnot(status==failure,!file.exists(publication))
    }
    stopifnot(identical(readLines(head),"HEAD: unchanged.cat"))
  }
  run_wrapper()
  tracked<-file.path(block,"nz_plots_nz","Nz.png")
  stopifnot(identical(bytes(tracked),bytes(original_output)))
  failing<-file.path(directory,"failed-rscript")
  writeLines(c("#!/bin/sh","exit 7"),failing)
  Sys.chmod(failing,"0755")
  run_wrapper(program=failing,failure=7)
  unlink(tracked)
  writeLines(c("#!/bin/sh","exit 0"),failing)
  run_wrapper(program=failing,failure=1)
  stopifnot(any(grepl("did not produce",readLines(log),fixed=TRUE)))

  dir.create(file.path(block,"alternate"))
  file.copy(input,file.path(block,"alternate"))
  cat(paste0("\nalternate={",paste(nz_names,collapse=","),"}\n"),file=block_file,append=TRUE)
  run_wrapper(input_block="alternate")
  stopifnot(identical(bytes(file.path(block,"nz_plots_alternate","Nz.png")),bytes(original_output)))
  # Optional truth remains optional for both plotting and block publication.
  writeLines(paste0("nz={",paste(nz_names,collapse=","),"}"),block_file)
  run_wrapper()

  manual<-paste(readLines("man/plot_nz.man.sh"),collapse="\n")
  for (key in names(replacements)) {
    manual<-gsub(paste0("@",key,"@"),replacements[[key]],manual,fixed=TRUE)
  }
  manual<-gsub("@BV:NZ_PLOTBLOCK@","nz",manual,fixed=TRUE)
  manual_file<-file.path(directory,"plot_nz.man.sh")
  writeLines(manual,manual_file)
  declarations<-system2("bash",c("-c",shQuote(
    'source "$1"; _inp_data; _outputs; _runcommand; trap - EXIT'),
    "bash",shQuote(manual_file)),stdout=TRUE)
  stopifnot(identical(declarations,c("nz","nz_plots_nz",
                                    paste("bash",file.path(runtime,"plot_nz.sh")))))
  cat("Default/explicit PNG byte identity, 5 wrapper cases, and output declarations passed.\n")
})
