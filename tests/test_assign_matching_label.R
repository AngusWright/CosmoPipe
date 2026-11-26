# Run from the repository root with Rscript tests/test_assign_matching_label.R.
# An optional first argument supplies the original script for full differential tests.

local({
  directory<-tempfile("assign-matching-label-tests-")
  dir.create(directory)
  on.exit(unlink(directory,recursive=TRUE))
  script<-"scripts/assign_matching_label.R"
  code<-parse(script)
  matching_expression<-which(vapply(code,function(expression) {
    is.call(expression) && identical(expression[[1]],as.name("if")) &&
      identical(expression[[2]],quote(!args$duplicates))
  },logical(1)))
  stopifnot(length(matching_expression)==1L)
  optimised<-code[[matching_expression]]
  original<-quote(if (!args$duplicates) {
    prediction=rep(NA,nrow(test_data))
    for (run_id in 1:ncol(idx$nn.idx)) {
      pred_id=which(is.na(prediction))
      if (length(pred_id)==0) break
      idx_start=idx$nn.idx[pred_id,run_id]
      if (any(duplicated(idx_start))) {
        sep_order=order(idx$nn.dists[pred_id,run_id])
        dups=sep_order[which(duplicated(idx_start[sep_order]))]
        prediction[pred_id][-dups]=train_data[[args$label]][idx_start][-dups]
      } else {
        prediction[pred_id]=train_data[[args$label]][idx_start]
      }
      idx$nn.dists[which(idx$nn.idx %in% prediction)]<-Inf
      idx$nn.idx[which(idx$nn.idx %in% prediction)]<-NA
    }
  } else {
    prediction=train_data[[args$label]][idx$nn.idx[,1]]
  })

  predict<-function(expression,indices,distances,labels,duplicates=FALSE) {
    environment<-list2env(list(
      args=list(duplicates=duplicates,label="label"),
      idx=list(nn.idx=indices,nn.dists=distances),
      train_data=data.frame(label=labels),
      test_data=data.frame(row=seq_len(nrow(indices)))
    ))
    eval(expression,environment)
    environment$prediction
  }
  kernel_cases<-0L
  compare<-function(indices,distances,labels,duplicates=FALSE) {
    evaluate<-function(expression) {
      tryCatch(list(value=predict(expression,indices,distances,labels,duplicates)),
               error=function(error) list(error=conditionMessage(error)))
    }
    expected<-evaluate(original)
    actual<-evaluate(optimised)
    stopifnot(identical(actual,expected))
    kernel_cases<<-kernel_cases+1L
  }

  set.seed(33891)
  labels<-list(
    seq_len(12), sample.int(12), rep(1:3,4), 101:112,
    c(1,2,NA_real_,NaN,Inf,-Inf,0,-1,2.5,12,3,7),
    c("1","01","1.0","2","3","source","NA",NA,"0","-1","12","1e0"),
    rep(c(TRUE,FALSE,NA),4),
    factor(rep(c("12","1","unknown"),4)),
    as.Date("2000-01-01")+seq_len(12),
    as.complex(seq_len(12)), as.raw(seq_len(12))
  )
  for (iteration in seq_len(25)) {
    indices<-matrix(sample.int(12,40*10,replace=TRUE),nrow=40)
    distances<-matrix(sample(0:6,length(indices),replace=TRUE),nrow=40)
    for (label in labels) compare(indices,distances,label)
  }
  # Ties, complete first-round matches, single neighbours, and permanently missing labels.
  compare(matrix(rep(1:12,each=3),ncol=3),matrix(0,12,3),seq_len(12))
  compare(matrix(1:12,ncol=1),matrix(0,12,1),seq_len(12))
  compare(matrix(rep(1:12,each=3),ncol=3),matrix(Inf,12,3),rep(NA_real_,12))
  compare(matrix(1L,40,8),matrix(0,40,8),seq_len(12))
  compare(matrix(1L,40,8),matrix(0,40,8),101:112)
  for (label in labels) {
    compare(matrix(sample.int(12,30,replace=TRUE),ncol=1),
            matrix(runif(30),ncol=1),label,duplicates=TRUE)
  }
  cat(kernel_cases,"exact matching-kernel comparisons passed.\n")

  reference_path<-commandArgs(trailingOnly=TRUE)
  if (length(reference_path)) {
    reference_path<-reference_path[[1]]
  } else {
    reference_path<-file.path(directory,"reference.R")
    reference_code<-code
    reference_code[[matching_expression]]<-original
    writeLines(vapply(reference_code,function(expression) {
      paste(deparse(expression,width.cutoff=500L),collapse="\n")
    },character(1)),reference_path)
  }
  rscript<-file.path(R.home("bin"),"Rscript")
  baseline_runner<-file.path(directory,"baseline_runner.R")
  optimised_runner<-file.path(directory,"optimised_runner.R")
  for (runner in c(baseline_runner,optimised_runner)) {
    source_path<-if (runner==baseline_runner) reference_path else script
    writeLines(c("set.seed(4701)",paste0("source(",encodeString(source_path,quote='"'),")")),runner)
  }
  cli_cases<-0L
  cli_compare<-function(training,target,options=character(),extension="rds",
                       features=c("x","y"),label="label",failure=FALSE,short=FALSE,
                       input_format="cat") {
    cli_cases<<-cli_cases+1L
    work<-file.path(directory,paste0("cli-",cli_cases))
    dir.create(work)
    train<-file.path(work,paste0("train.",input_format))
    input<-file.path(work,paste0("input.",input_format))
    output<-file.path(work,paste0("output.",extension))
    helpRfuncs::write.file(training,file=train)
    helpRfuncs::write.file(target,file=input)
    arguments<-c(if (short) "-t" else "--train",train,
                 if (short) "-i" else "--input",input,
                 if (short) "-o" else "--output",output,
                 if (short) "-l" else "--label",label,
                 if (short) "-f" else "--features",features,options)
    log<-file.path(work,"run.log")
    run<-function(runner) {
      status<-system2(rscript,c("--vanilla",shQuote(runner),shQuote(arguments)),
                      stdout=log,stderr=log)
      messages<-readLines(log,warn=FALSE)
      if (input_format=="txt") {
        # fread's verbose timings vary even between two runs of the original.
        timing<-grepl("^ *([+] *)?[0-9]+\\.[0-9]+s",messages)
        messages[timing]<-gsub("[0-9]+\\.[0-9]+s","<elapsed>s",messages[timing])
        messages[timing]<-gsub("\\( *[0-9]+%\\)","(<percent>%)",messages[timing])
        messages<-gsub(" in [0-9:]+\\.[0-9]+ wall clock time",
                       " in <elapsed> wall clock time",messages)
      }
      output_data<-if (file.exists(output)) {
        if (extension=="fits") helpRfuncs::read.file(output,extname="Main") else
          helpRfuncs::read.file(output)
      } else NULL
      list(status=status,log=messages,
           bytes=if (file.exists(output)) readBin(output,"raw",n=file.size(output)) else NULL,
           data=output_data)
    }
    baseline<-run(baseline_runner)
    if (file.exists(output)) unlink(output)
    actual<-run(optimised_runner)
    if (!identical(actual,baseline)) {
      cat(paste(actual$log,collapse="\n"),"\n")
      stop("CLI comparison failed for case ",cli_cases)
    }
    stopifnot(if (failure) actual$status!=0 else actual$status==0)
    if (failure) stopifnot(is.null(actual$bytes))
  }

  training<-data.frame(x=rnorm(120),y=rnorm(120),label=sample.int(120))
  target<-data.frame(x=rnorm(170),y=rnorm(170),unused=seq_len(170))
  cli_compare(training,target)
  cli_compare(training,target,extension="cat")
  cli_compare(training,target,extension="fits")
  cli_compare(training,target,extension="txt",short=TRUE)
  cli_compare(training,target,options="--duplicates")
  cli_compare(training,target,options=c("--nodup_nmatch","1"))
  cli_compare(training,target,options=c("--nodup_nmatch","15","--sparse","3"))
  cli_compare(training,target,options=c("--duplicates","--sparse","2"))
  cli_compare(training,target,options=c("--extname","IGNORED_BY_ORIGINAL"))
  cli_compare(training,target,features="x,y")
  cli_compare(training,target,features="x y")
  cli_compare(training,target,features=c("X","Y"),label="LABEL")
  cli_compare(transform(training,label=paste0("object-",label)),target,
              options=c("--nodup_nmatch","12"),extension="cat")
  cli_compare(transform(training,label=as.character(label)),target,
              options=c("--nodup_nmatch","12"))
  cli_compare(training,target,features=c("x","missing"),failure=TRUE)
  cli_compare(training,target,label="absent",failure=TRUE)
  cli_compare(training,target,options=c("--nodup_nmatch","121"),failure=TRUE)
  bad_target<-target
  bad_target$x[1]<-NA_real_
  cli_compare(training,bad_target,failure=TRUE,input_format="txt")
  cli_compare(training,transform(target,x=0),failure=TRUE)

  # Help text and all parser flags/defaults must also stay unchanged.
  log<-file.path(directory,"help.log")
  help_output<-lapply(c(reference_path,script),function(source_path) {
    runner<-file.path(directory,"help_runner.R")
    writeLines(paste0("source(",encodeString(source_path,quote='"'),")"),runner)
    status<-system2(rscript,c("--vanilla",shQuote(runner),"--help"),stdout=log,stderr=log)
    list(status=status,output=readLines(log,warn=FALSE))
  })
  stopifnot(identical(help_output[[1]],help_output[[2]]))
  cat(cli_cases,"byte-identical catalogue comparisons, matching CLI diagnostics",
      "(excluding fread timings), and unchanged help passed.\n")

  set.seed(844)
  indices<-matrix(sample.int(3000,8000*40,replace=TRUE),nrow=8000)
  distances<-matrix(runif(length(indices)),nrow=8000)
  times<-vapply(list(original,optimised),function(expression) {
    unname(system.time(predict(expression,indices,distances,seq_len(3000)))[["elapsed"]])
  },numeric(1))
  compare(indices,distances,seq_len(3000))
  cat(sprintf("Matching benchmark (8000 targets, 3000 training rows, k=40): %.3fs -> %.3fs (%.1fx).\n",
              times[1],times[2],times[1]/times[2]))
})
