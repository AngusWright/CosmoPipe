# Run from the repository root with Rscript tests/test_plot_transfer_function.R.

local({
  directory<-tempfile("transfer-coverage-tests-")
  dir.create(directory)
  on.exit(unlink(directory,recursive=TRUE))
  root<-normalizePath(".")
  rscript<-file.path(R.home("bin"),"Rscript")
  log<-file.path(directory,"run.log")
  execute<-function(script,arguments,error=NULL) {
    status<-system2(rscript,c("--vanilla",shQuote(script),shQuote(arguments)),
                    stdout=log,stderr=log)
    messages<-paste(readLines(log,warn=FALSE),collapse="\n")
    if (is.null(error)) {
      if (status!=0) stop(messages)
    } else {
      stopifnot(status!=0,grepl(error,messages,fixed=TRUE))
    }
    messages
  }
  deep<-c(1,1,2,4,4,4,6,6)
  wide<-c(1,2,1,3,3,4,4,1)
  deep_file<-file.path(directory,"deep.txt")
  wide_file<-file.path(directory,"wide.txt")
  transfer_file<-file.path(directory,"transfer.txt")
  helpRfuncs::write.file(data.frame(groupID=deep),file=deep_file)
  helpRfuncs::write.file(data.frame(groupID=wide),file=wide_file)
  execute("scripts/compute_transfer_function.R",
          c("-d",deep_file,"-w",wide_file,"--deep_dim","2","3",
            "--wide_dim","2","2","--ncluster","Inf","-o",transfer_file))
  expected<-matrix(0,6,4)
  for (i in seq_along(deep)) expected[deep[i],wide[i]]<-expected[deep[i],wide[i]]+1
  stopifnot(identical(unname(as.matrix(helpRfuncs::read.file(transfer_file))),
                      matrix(as.integer(expected),6,4)))

  runner<-file.path(directory,"runner.R")
  metadata<-file.path(directory,"metadata.rds")
  writeLines(c(
    "library(kohonen)",
    "plots<-list()",
    'trace("plot.kohonen",where=asNamespace("kohonen"),print=FALSE,',
    'tracer=quote(plots[[length(plots)+1L]] <<- list(grid=x$grid$pts,codes=x$codes[[1]],',
    'type=type,colours=bgcol,heatkey=heatkey)))',
    paste0("source(",encodeString(file.path(root,"scripts","plot_transfer_function.R"),quote='"'),")"),
    paste0("saveRDS(list(deep_counts=deep_counts,wide_counts=wide_counts,",
           "deep_links=deep_links,wide_links=wide_links,total=total,plots=plots),",
           encodeString(metadata,quote='"'),")")
  ),runner)
  output<-file.path(directory,"coverage.pdf")
  arguments<-c("--input",transfer_file,"--deep_dim","2","3","--wide_dim","2","2",
               "--ncluster","Inf","--output",output)
  execute(runner,arguments)
  result<-readRDS(metadata)
  stopifnot(identical(result$deep_counts,c(2,1,0,3,0,2)),
            identical(result$wide_counts,c(3,1,2,2)),
            identical(result$deep_links,c(2,1,0,2,0,2)),
            identical(result$wide_links,c(3,1,1,2)),result$total==8,
            length(result$plots)==4L,
            identical(result$plots[[1]]$grid,kohonen::somgrid(2,3)$pts),
            identical(result$plots[[2]]$grid,kohonen::somgrid(2,2)$pts))
  for (i in 1:4) {
    values<-list(result$deep_counts,result$wide_counts,
                 result$deep_links,result$wide_links)[[i]]
    expected_property<-log10(1+values)
    palette<-if (i<=2) colorRampPalette(c("#DBEAFE","#2563EB","#172554")) else
      colorRampPalette(c("#EDE9FE","#7C3AED","#3B0764"))
    expected_colours<-palette(100)[1L+floor(99*expected_property)]
    expected_colours[values==0]<-"#D1D5DB"
    stopifnot(identical(as.numeric(result$plots[[i]]$codes),expected_property),
              identical(result$plots[[i]]$type,"mapping"),
              identical(result$plots[[i]]$colours,expected_colours),
              identical(result$plots[[i]]$heatkey,FALSE))
  }
  check_pdf<-function(file) {
    stopifnot(file.size(file)>3000,rawToChar(readBin(file,"raw",n=5))=="%PDF-")
  }
  check_pdf(output)
  preview<-Sys.getenv("TRANSFER_PLOT_PREVIEW_DIR")
  if (nzchar(preview)) {
    dir.create(preview,recursive=TRUE,showWarnings=FALSE)
    file.copy(output,file.path(preview,"coverage.pdf"),overwrite=TRUE)
  }
  cases<-1L
  run_case<-function(values,deep_dim=c(2,3),wide_dim=c(2,2),ncluster=Inf,
                     error=NULL,header=TRUE) {
    cases<<-cases+1L
    input<-file.path(directory,paste0("case-",cases,".txt"))
    pdf<-file.path(directory,paste0("case-",cases,".pdf"))
    if (header) helpRfuncs::write.file(values,file=input) else
      write.table(values,input,row.names=FALSE,col.names=FALSE)
    messages<-execute(runner,c("--input",input,"--output",pdf,
                               "--deep_dim",deep_dim,"--wide_dim",wide_dim,
                               "--ncluster",ncluster),error=error)
    if (is.null(error)) {
      check_pdf(pdf)
      measured<-readRDS(metadata)
      stopifnot(isTRUE(all.equal(measured$deep_counts,unname(rowSums(values)))),
                isTRUE(all.equal(measured$wide_counts,unname(colSums(values)))))
      stopifnot(length(measured$plots)==if (is.finite(ncluster)) 0L else 4L)
      if (nzchar(preview) && is.finite(ncluster) && ncluster>1) {
        file.copy(pdf,file.path(preview,"clustered.pdf"),overwrite=TRUE)
      }
    } else stopifnot(!file.exists(pdf))
    invisible(messages)
  }
  run_case(expected,header=FALSE)
  zero_message<-run_case(matrix(0,6,4))
  stopifnot(grepl("no paired sources",zero_message,fixed=TRUE))
  run_case(matrix(1,6,4))
  run_case(matrix(c(1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0),6,4))
  run_case(matrix(1,1,1),deep_dim=c(1,1),wide_dim=c(1,1))
  run_case(matrix(0,1,1),deep_dim=c(1,1),wide_dim=c(1,1))
  run_case(matrix(c(1,0,2,0,0,0,0,1,0),3,3),ncluster=3)
  run_case(matrix(1,1,1),ncluster=1)
  run_case(expected[-1,,drop=FALSE],error="Transfer dimensions disagree")
  bad<-expected; bad[1,1]<--1
  run_case(bad,error="non-negative integer")
  bad[1,1]<-NA_real_
  run_case(bad,error="finite non-negative")
  bad[1,1]<-0.5
  run_case(bad,error="integer source counts")
  run_case(expected,deep_dim=c(0,3),error="two finite positive integers")
  run_case(expected,wide_dim=c(2,2.5),error="two finite positive integers")
  run_case(expected,deep_dim=NA,error="two finite positive integers")
  run_case(expected,ncluster=0,error="positive integer or Inf")
  defaults_runner<-file.path(directory,"defaults_runner.R")
  writeLines(c(
    paste0("tryCatch(source(",encodeString(file.path(root,"scripts","plot_transfer_function.R"),quote='"'),
           "),error=function(e) { if (!grepl('Transfer dimensions disagree',conditionMessage(e))) stop(e) })"),
    paste0("saveRDS(args,",encodeString(metadata,quote='"'),")")
  ),defaults_runner)
  execute(defaults_runner,c("--input",transfer_file,"--output",file.path(directory,"defaults.pdf")))
  defaults<-readRDS(metadata)
  stopifnot(identical(defaults$deep_dim,c(75,150)),identical(defaults$wide_dim,c(21,21)),
            identical(defaults$ncluster,Inf))
  cases<-cases+1L
  cat("Passed",cases,"transfer plotting cases with upstream integration and kohonen plotting checks.\n")
})
