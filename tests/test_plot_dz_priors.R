# Run from the repository root with Rscript tests/test_plot_dz_priors.R.

local({
  directory<-tempfile("plot-dz-priors-tests-")
  dir.create(directory)
  on.exit(unlink(directory,recursive=TRUE))
  rscript<-file.path(R.home("bin"),"Rscript")
  root<-normalizePath(".")
  block<-file.path(directory,"storage","block")
  dir.create(block,recursive=TRUE)
  for (name in c("nzbias_N","nzcov_N")) dir.create(file.path(block,name))
  edges<-c(0.1,0.3,0.7)
  binstrings<-c("_ZB0p1t0p3","_ZB0p3t0p7")
  shifts<-cbind(c(-0.02,-0.01,0,0.01,0.02),c(0.03,0.01,-0.01,-0.02,0))
  stretches<-cbind(c(0.01,0.02,-0.01,0.04,0.03),c(-0.03,0.01,0.02,-0.01,0.04))
  calib<-reference<-character()
  expected_widths<-matrix(NA_real_,5,2)
  for (bin in 1:2) {
    redshifts<-c(0.05,0.15,0.3,0.5)+bin*0.4
    for (realisation in 1:5) {
      stem<-paste0("_N",binstrings[bin],"_",realisation,".cat")
      ref_file<-file.path(directory,paste0("reference",stem))
      cal_file<-file.path(directory,paste0("calibration",stem))
      ref<-data.frame(z=redshifts,weight=1,SOMweight=1)
      cal<-transform(ref,z=(z-mean(z))*(1+stretches[realisation,bin])+
                       mean(z)+shifts[realisation,bin])
      helpRfuncs::write.file(ref,file=ref_file)
      helpRfuncs::write.file(cal,file=cal_file)
      calib<-c(calib,cal_file)
      reference<-c(reference,ref_file)
      expected_widths[realisation,bin]<-helpRfuncs::weighted.sd(cal$z,rep(1,4))-
        helpRfuncs::weighted.sd(ref$z,rep(1,4))
    }
  }
  log<-file.path(directory,"run.log")
  execute<-function(script,arguments) {
    status<-system2(rscript,c("--vanilla",shQuote(script),shQuote(arguments)),
                    stdout=log,stderr=log)
    if (status!=0) stop(paste(readLines(log,warn=FALSE),collapse="\n"))
  }
  execute("scripts/compute_dz_priors.R",
          c("-c",calib,"-r",reference,"--patchstrings","N",
            "--binstrings",binstrings,"-cw","weight","-w","weight",
            "-g","SOMweight","-z","z","--syserr","0",
            "--biasoutbase",file.path(block,"nzbias"),"--biasout","Nz_biases.txt",
            "--covoutbase",file.path(block,"nzcov"),"--covout","Nz_covariance.txt"))
  bias_file<-file.path(block,"nzbias_N","wSig_Nz_biases.txt")
  cov_file<-file.path(block,"nzcov_N","wSig_Nz_covariance.txt")
  expected_bias<-colMeans(cbind(shifts,expected_widths))
  expected_cov<-cov(cbind(shifts,expected_widths))
  stopifnot(isTRUE(all.equal(scan(bias_file,quiet=TRUE),unname(expected_bias),tolerance=1e-12)),
            isTRUE(all.equal(unname(as.matrix(read.table(cov_file))),unname(expected_cov),tolerance=1e-12)))

  runner<-file.path(directory,"plot_runner.R")
  metadata<-file.path(directory,"metadata.rds")
  writeLines(c(paste0("source(",encodeString(file.path(root,"scripts","plot_dz_priors.R"),quote='"'),")"),
               paste0("saveRDS(list(bias=bias, uncertainty=uncertainty, covariance=covariance, ",
                      "correlation=correlation),",encodeString(metadata,quote='"'),")")),runner)
  output<-file.path(directory,"plots")
  arguments<-c("--bias",bias_file,"--covariance",cov_file,
               "--tomolims",edges,"--output",output,"--patch","N")
  execute(runner,arguments)
  measured<-readRDS(metadata)
  stopifnot(isTRUE(all.equal(measured$bias,unname(expected_bias),tolerance=1e-12)),
            isTRUE(all.equal(measured$uncertainty,sqrt(unname(diag(expected_cov))),tolerance=1e-12)),
            isTRUE(all.equal(measured$correlation,unname(cov2cor(expected_cov)),tolerance=1e-12)),
            any(abs(measured$covariance[1:2,3:4])>0))
  products<-c("nzbias.pdf","width_bias.pdf","covariance.pdf","correlation.pdf")
  check_pdfs<-function(folder) {
    stopifnot(setequal(list.files(folder),products))
    for (product in products) {
      file<-file.path(folder,product)
      stopifnot(file.size(file)>1000,rawToChar(readBin(file,"raw",n=5))=="%PDF-")
    }
  }
  check_pdfs(output)

  cases<-1L
  run_case<-function(bias,covariance,edges=c(0.1,0.3,0.7),error=NULL) {
    cases<<-cases+1L
    work<-file.path(directory,paste0("case-",cases))
    dir.create(work)
    bfile<-file.path(work,"bias.txt")
    cfile<-file.path(work,"covariance.txt")
    helpRfuncs::write.file(bias,file=bfile,col.names=FALSE)
    helpRfuncs::write.file(covariance,file=cfile,col.names=FALSE)
    out<-file.path(work,"plots")
    status<-system2(rscript,c("--vanilla",shQuote(runner),"--bias",shQuote(bfile),
                              "--covariance",shQuote(cfile),"--tomolims",edges,
                              "--output",shQuote(out)),stdout=log,stderr=log)
    messages<-paste(readLines(log,warn=FALSE),collapse="\n")
    if (is.null(error)) {
      if (status!=0) stop(messages)
      check_pdfs(out)
    } else {
      stopifnot(status!=0,grepl(error,messages,fixed=TRUE),!dir.exists(out))
    }
    invisible(messages)
  }
  run_case(c(0.02,-0.01),matrix(c(0.04,0.01,0.01,0.09),2),edges=c(0.1,0.7))
  zero_cov<-expected_cov
  zero_cov[4,]<-zero_cov[,4]<-0
  warning_message<-run_case(expected_bias,zero_cov)
  stopifnot(grepl("undefined correlations",warning_message,fixed=TRUE))
  run_case(rep(0,4),matrix(0,4,4))
  run_case(expected_bias[-1],expected_cov,error="joint bias vector")
  run_case(expected_bias,expected_cov[-1,-1],error="2N rows and columns")
  run_case(expected_bias,expected_cov,edges=c(0.1,0.7,0.3),error="strictly increasing")
  asymmetric<-expected_cov
  asymmetric[1,2]<-asymmetric[1,2]+0.1
  run_case(expected_bias,asymmetric,error="symmetric")
  negative<-expected_cov
  negative[1,1]<--1
  run_case(expected_bias,negative,error="non-negative")
  run_case(c(NA_real_,expected_bias[-1]),expected_cov,error="finite numeric")
  impossible<-diag(4)
  impossible[1,2]<-impossible[2,1]<-2
  run_case(expected_bias,impossible,error="outside [-1, 1]")
  impossible<-diag(c(0,1,1,1))
  impossible[1,2]<-impossible[2,1]<-0.1
  run_case(expected_bias,impossible,error="zero-variance")

  runtime<-file.path(directory,"scripts")
  dir.create(runtime)
  file.copy("scripts/plot_dz_priors.R",runtime)
  source<-paste(readLines("scripts/plot_dz_priors.sh"),collapse="\n")
  replacements<-c(RUNROOT=directory,STORAGEPATH="storage",DATABLOCK="block",
                   SCRIPTPATH="scripts",P_RSCRIPT=shQuote(rscript),ALLPATCH="ALL",
                   "BV:PATCHLIST"="N N S","BV:TOMOLIMS"="0.1 0.3 0.7")
  for (key in names(replacements)) {
    source<-gsub(paste0("@",key,"@"),replacements[[key]],source,fixed=TRUE)
  }
  block_file<-file.path(directory,"block.txt")
  publication<-file.path(directory,"published.txt")
  writeLines(c("nzbias_N={Nz_biases.txt}","nzcov_N={Nz_covariance.txt}"),block_file)
  head<-file.path(block,"head.txt")
  writeLines("HEAD: unchanged.cat",head)
  wrapper<-file.path(directory,"wrapper.sh")
  writeLines(c(
    paste0("BLOCK_FILE=",shQuote(block_file)),
    paste0("PUBLICATION=",shQuote(publication)),
    '_message() { printf "%b" "$1"; }',
    '_read_datablock() { grep "^${1}=" "$BLOCK_FILE" || true; }',
    '_blockentry_to_filelist() { local term=${1##*=}; term=${term//\\{/}; term=${term//\\}/}; echo "${term//,/ }"; }',
    '_write_datablock() { printf "%s=%s\\n" "$1" "$2" >> "$PUBLICATION"; }',
    source
  ),wrapper)
  wrapper_run<-function(error=NULL) {
    if (file.exists(publication)) unlink(publication)
    status<-system2("bash",shQuote(wrapper),stdout=log,stderr=log)
    messages<-paste(readLines(log,warn=FALSE),collapse="\n")
    if (is.null(error)) {
      if (status!=0) stop(messages)
    } else {
      stopifnot(status!=0,grepl(error,messages,fixed=TRUE),!file.exists(publication))
    }
  }
  wrapper_run()
  check_pdfs(file.path(block,"dz_priors_plots_N"))
  stopifnot(identical(readLines(head),"HEAD: unchanged.cat"),
            identical(readLines(publication),
                      paste0("dz_priors_plots_N=",paste(products,collapse=" "))))
  for (name in c("nzbias","nzcov")) {
    dir.create(file.path(block,paste0(name,"_S")))
    files<-list.files(file.path(block,paste0(name,"_N")),full.names=TRUE)
    file.copy(files,file.path(block,paste0(name,"_S")))
  }
  writeLines(c("nzbias_N={Nz_biases.txt}","nzcov_N={Nz_covariance.txt}",
               "nzbias_S={Nz_biases.txt}","nzcov_S={Nz_covariance.txt}"),block_file)
  wrapper_run()
  check_pdfs(file.path(block,"dz_priors_plots_S"))
  stopifnot(identical(readLines(publication),
                      paste0("dz_priors_plots_",c("N","S"),"=",paste(products,collapse=" "))))
  writeLines("nzbias_N={Nz_biases.txt}",block_file)
  wrapper_run("expected one nzbias and one nzcov")
  writeLines(character(),block_file)
  wrapper_run("no compute_dz_priors outputs")
  writeLines(c("nzbias_N={Nz_biases.txt}","nzcov_N={Nz_covariance.txt}"),block_file)
  helpRfuncs::write.file(asymmetric,file=cov_file,col.names=FALSE)
  wrapper_run("symmetric")
  unlink(cov_file)
  wrapper_run("missing dz prior input")

  manual<-paste(readLines("man/plot_dz_priors.man.sh"),collapse="\n")
  for (key in names(replacements)) {
    manual<-gsub(paste0("@",key,"@"),replacements[[key]],manual,fixed=TRUE)
  }
  manual_file<-file.path(directory,"plot_dz_priors.man.sh")
  writeLines(manual,manual_file)
  declarations<-system2("bash",c("-c",shQuote(
    paste('source "$1"; _inp_data; _outputs; _inp_var; _runcommand; trap - EXIT')),
    "bash",shQuote(manual_file)),stdout=TRUE)
  stopifnot(all(c("nzbias_N nzcov_N","dz_priors_plots_N",
                  "nzbias_ALLcomb nzcov_ALLcomb","dz_priors_plots_ALLcomb") %in% declarations),
            any(grepl("BV:TOMOLIMS",declarations,fixed=TRUE)),
            tail(declarations,1)==paste("bash",file.path(directory,"scripts","plot_dz_priors.sh")))
  cat(cases,"R plotting cases, 6 wrapper cases, and processing declarations passed.\n")
})
