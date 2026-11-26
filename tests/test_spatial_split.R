# Run from the repository root with Rscript tests/test_spatial_split.R.
# An optional first argument supplies the original script for full differential tests.

local({
  directory<-tempfile("spatial-split-tests-")
  dir.create(directory)
  on.exit(unlink(directory,recursive=TRUE))
  rscript<-file.path(R.home("bin"),"Rscript")
  script<-"scripts/spatial_split.R"
  code<-parse(script)
  find_if<-function(condition) {
    which(vapply(code,function(expression) {
      is.call(expression) && identical(expression[[1]],as.name("if")) &&
        identical(expression[[2]],condition)
    },logical(1)))
  }
  binning_id<-find_if(quote(nsplit.x==1 & nsplit.y>1))
  output_id<-find_if(quote(bins_only))
  threshold_id<-find_if(quote(nsplitkeep!=nsplit))
  stopifnot(length(binning_id)==1L,length(output_id)==1L,length(threshold_id)==1L)
  original_binning<-quote(if (nsplit.x==1 & nsplit.y>1) {
    if (any(tmp$y==badval)) {
      bins<-rep(NA,nrow(tmp))
      good.y<-tmp$y!=badval
      bins[good.y]<-with(tmp[good.y,],tapply(1:length(y),list(y=cut(y,breaks=nsplit.y,include.lowest=TRUE))))
      bins[!good.y]<-sample(1:nsplit.y,size=length(which(!good.y)),replace=TRUE)
    } else {
      bins<-with(tmp,tapply(1:nrow(tmp),list(y=cut(y,breaks=nsplit.y,include.lowest=TRUE))))
    }
  } else if (nsplit.y==1 & nsplit.x>1) {
    if (any(tmp$x==badval)) {
      bins<-rep(NA,nrow(tmp))
      good.x<-tmp$x!=badval
      bins[good.x]<-with(tmp[good.x,],tapply(1:length(x),list(x=cut(x,breaks=nsplit.x,include.lowest=TRUE))))
      bins[!good.x]<-sample(1:nsplit.x,size=length(which(!good.x)),replace=TRUE)
    } else {
      bins<-with(tmp,tapply(1:nrow(tmp),list(x=cut(x,breaks=nsplit.x,include.lowest=TRUE))))
    }
  } else if (nsplit.x==1 & nsplit.y==1) {
    bins<-rep(1,nrow(tmp))
  } else {
    if (any(tmp$x==badval) | any(tmp$y==badval)) {
      bins<-rep(NA,nrow(tmp))
      good.x<-tmp$x!=badval
      good.y<-tmp$y!=badval
      good<-good.x & good.y
      bins[good]<-with(tmp[good,],tapply(1:length(x),
        list(x=cut(x,breaks=nsplit.x,include.lowest=TRUE),
             y=cut(y,breaks=nsplit.y,include.lowest=TRUE))))
      bins[!good]<-sample(1:nsplit,size=length(which(!good)),replace=TRUE)
    } else {
      bins<-with(tmp,tapply(1:nrow(tmp),
        list(x=cut(x,breaks=nsplit.x,include.lowest=TRUE),
             y=cut(y,breaks=nsplit.y,include.lowest=TRUE))))
    }
  })
  original_output<-quote(if (bins_only) {
    if (nsplit!=nsplitkeep) {
      bins_shuffle<-rep(0,length(bins))
      nwritten<-0
      for (i in sample(seq(1,nsplit.x*nsplit.y))) {
        sel<-which(bins==i)
        if (length(sel)!=0) {
          nwritten<-nwritten+1
          bins_shuffle[which(bins==i)]<-nwritten
        }
        if (nwritten==nsplitkeep) break
      }
      bins<-bins_shuffle
    }
    cat$spatial_bins<-bins
    helpRfuncs::write.file(file=output.cats[1],cat)
  } else {
    nwritten<-0
    for (i in sample(seq(1,nsplit.x*nsplit.y))) {
      out<-cat[which(bins==i),]
      if (nrow(out)!=0) {
        nwritten<-nwritten+1
        helpRfuncs::write.file(file=output.cats[nwritten],out)
      }
      if (nwritten==nsplitkeep) break
    }
    if (nwritten==0) stop("Nothing was written to disk?!")
  })
  reference_path<-commandArgs(trailingOnly=TRUE)
  if (length(reference_path)) {
    reference_path<-reference_path[[1]]
  } else {
    reference_path<-file.path(directory,"reference.R")
    reference_code<-code
    reference_code[[binning_id]]<-original_binning
    reference_code[[output_id]]<-original_output
    reference_code<-reference_code[-threshold_id]
    writeLines(vapply(reference_code,function(expression) {
      paste(deparse(expression,width.cutoff=500L),collapse="\n")
    },character(1)),reference_path)
  }

  cases<-0L
  run_case<-function(data,nsplit=4L,keep=nsplit,bins_only=TRUE,sphere=FALSE,asp=1,
                     compare=TRUE,error=NULL,format="cat",seed=812) {
    cases<<-cases+1L
    work<-file.path(directory,as.character(cases))
    dir.create(work)
    input<-file.path(work,paste0("input.",format))
    helpRfuncs::write.file(data,file=input)
    outputs<-file.path(work,paste0("output-",seq_len(if (bins_only) 1 else keep),".",format))
    metadata<-file.path(work,"metadata.rds")
    arguments<-c("-i",input,"-n",nsplit,"-k",keep,"-a",asp,"-v","x","y",
                 if (bins_only) "--binsonly",if (sphere) "--sphere","-o",outputs)
    execute<-function(source_path) {
      runner<-file.path(work,"runner.R")
      writeLines(c(paste0("set.seed(",seed,")"),
        paste0("source(",encodeString(source_path,quote='"'),")"),
        paste0("saveRDS(list(bins=bins, nx=nsplit.x, ny=nsplit.y, seed=.Random.seed),",
               encodeString(metadata,quote='"'),")")),runner)
      log<-file.path(work,"run.log")
      status<-system2(rscript,c("--vanilla",shQuote(runner),shQuote(as.character(arguments))),
                      stdout=log,stderr=log)
      list(status=status,log=paste(readLines(log,warn=FALSE),collapse="\n"),
           outputs=lapply(outputs,function(file) if (file.exists(file)) helpRfuncs::read.file(file) else NULL),
           bytes=lapply(outputs,function(file) if (file.exists(file)) readBin(file,"raw",n=file.size(file)) else NULL),
           metadata=if (file.exists(metadata)) readRDS(metadata) else NULL)
    }
    if (compare) {
      expected<-execute(reference_path)
      if (expected$status!=0) stop(expected$log)
      unlink(c(outputs,metadata))
    }
    result<-execute(script)
    if (!is.null(error)) {
      stopifnot(result$status!=0,grepl(error,result$log,fixed=TRUE),
                all(vapply(result$outputs,is.null,logical(1))))
      return(invisible(result))
    }
    if (result$status!=0) stop(result$log)
    if (compare) {
      stopifnot(identical(result$outputs,expected$outputs),
                identical(result$bytes,expected$bytes),
                identical(result$metadata,expected$metadata))
    }
    invisible(result)
  }

  regular<-expand.grid(x=seq(0,1,length.out=21),y=seq(0,1,length.out=21))
  regular$payload<-seq_len(nrow(regular))
  run_case(regular)
  run_case(regular,keep=2L)
  run_case(regular,bins_only=FALSE)
  run_case(regular,keep=2L,bins_only=FALSE)
  run_case(regular,nsplit=1L)
  run_case(regular,nsplit=6L,keep=3L)
  run_case(regular,nsplit=9L,bins_only=FALSE)
  run_case(transform(regular,x=x/100),nsplit=4L,keep=2L)
  run_case(transform(regular,y=y/100),nsplit=4L,keep=2L,bins_only=FALSE)
  run_case(transform(regular,x=x+10,y=y*4-2),sphere=TRUE)
  run_case(transform(regular,x=x+10,y=y*4-2),sphere=TRUE,keep=2L)
  run_case(regular,nsplit=6L,keep=3L,format="rds")
  bad_x<-regular
  bad_x$x[c(2,7,17)]<--999
  run_case(bad_x,keep=2L)
  run_case(bad_x,keep=2L,asp=1000)
  bad_y<-regular
  bad_y$y[c(2,7,17)]<--999
  run_case(bad_y,keep=2L)
  bad_both<-bad_x
  bad_both$y[c(30,40)]<--999
  run_case(bad_both,keep=2L)
  run_case(bad_x,sphere=TRUE)

  fixture<-function(counts) {
    data.frame(x=rep(c(0,1,0,1),counts),y=rep(c(0,0,1,1),counts),
               cell=rep(1:4,counts))
  }
  low<-fixture(c(100,100,100,10))
  for (seed in 1:5) {
    result<-run_case(low,keep=2L,compare=FALSE,format="rds",seed=seed)
    selected<-result$outputs[[1]]$spatial_bins
    set.seed(seed)
    order<-sample(seq_len(4))
    expected<-head(order[order!=4],2)
    stopifnot(identical(selected,as.numeric(match(low$cell,expected,nomatch=0L))),
              all(selected[low$cell==4]==0),
              grepl("Excluding low-occupation splits: 4",result$log,fixed=TRUE))
  }
  result<-run_case(low,keep=2L,bins_only=FALSE,compare=FALSE,format="rds")
  stopifnot(all(vapply(result$outputs,function(out) !any(out$cell==4),logical(1))),
            all(vapply(result$outputs,nrow,integer(1))==100L))
  run_case(low) # Keeping all splits must retain the small split too.
  run_case(low,bins_only=FALSE)
  boundary<-fixture(c(100,100,50,0))
  result<-run_case(boundary,keep=3L,compare=FALSE,format="rds")
  stopifnot(all(result$outputs[[1]]$spatial_bins>0)) # Exactly half is eligible.
  result<-run_case(fixture(c(100,0,0,10)),keep=1L,compare=FALSE,format="rds")
  stopifnot(all(result$outputs[[1]]$spatial_bins[result$outputs[[1]]$cell==4]==0))
  run_case(fixture(c(100,0,0,10)),bins_only=FALSE) # Preserve empty-cell handling.
  insufficient<-fixture(c(100,100,10,10))
  run_case(insufficient,keep=3L,compare=FALSE,error="Only 2 splits meet")
  run_case(insufficient,keep=3L,bins_only=FALSE,compare=FALSE,error="Only 2 splits meet")
  run_case(regular,keep=5L,compare=FALSE,error="cannot exceed")
  run_case(regular,nsplit=0L,compare=FALSE,error="positive finite integer")
  run_case(regular,nsplit=1.5,keep=1L,compare=FALSE,error="positive finite integer")
  run_case(regular,asp=0,compare=FALSE,error="not positive")
  run_case(transform(regular,x=0),compare=FALSE,error="non-zero ranges")
  missing<-regular
  missing$x[1]<-NA_real_
  run_case(missing,compare=FALSE,format="rds",error="finite numeric")

  # A failed occupancy check must stop the pipeline wrapper before joining old IDs.
  fake_rscript<-file.path(directory,"failed-rscript")
  writeLines(c("#!/bin/sh","exit 9"),fake_rscript)
  Sys.chmod(fake_rscript,"0755")
  wrapper<-paste(readLines("scripts/spatial_split.sh"),collapse="\n")
  replacements<-c("DB:DATAHEAD"=file.path(directory,"input.cat"),
                   P_RSCRIPT=shQuote(fake_rscript),RUNROOT=directory,SCRIPTPATH="scripts",
                   "BV:NSPLIT"="4","BV:NSPLITKEEP"="3","BV:SPLITASP"="1",
                   "BV:RANAME"="x","BV:DECNAME"="y",MACHINE="test",PYTHON3BIN="python")
  for (key in names(replacements)) {
    wrapper<-gsub(paste0("@",key,"@"),replacements[[key]],wrapper,fixed=TRUE)
  }
  wrapper_file<-file.path(directory,"wrapper.sh")
  publication<-file.path(directory,"published")
  writeLines(c(
    '_message() { printf "%b" "$1"; }',
    paste0('_replace_datahead() { touch ',shQuote(publication),'; }'),
    wrapper),wrapper_file)
  status<-system2("bash",shQuote(wrapper_file),stdout=FALSE,stderr=FALSE)
  stopifnot(status==9,!file.exists(publication))
  cat(cases,"spatial split compatibility/selection/error cases and wrapper failure propagation passed.\n")

  remap_original<-function(bins,nsplit,keep) {
    shuffled<-rep(0,length(bins))
    written<-0L
    for (i in sample(seq_len(nsplit))) {
      selected<-which(bins==i)
      if (length(selected)) {
        written<-written+1L
        shuffled[which(bins==i)]<-written
      }
      if (written==keep) break
    }
    shuffled
  }
  remap_fast<-function(bins,nsplit,keep) {
    occupation<-tabulate(bins,nbins=nsplit)
    eligible<-occupation>0 & occupation>=0.5*median(occupation[occupation>0])
    order<-sample(seq_len(nsplit))
    selected<-head(order[eligible[order]],keep)
    mapping<-numeric(nsplit)
    mapping[selected]<-seq_along(selected)
    mapping[bins]
  }
  bins<-rep(seq_len(400),length.out=300000)
  set.seed(74)
  before<-remap_original(bins,400,150)
  set.seed(74)
  after<-remap_fast(bins,400,150)
  stopifnot(identical(before,after))
  times<-vapply(list(remap_original,remap_fast),function(f) {
    unname(system.time(f(bins,400,150))[["elapsed"]])
  },numeric(1))
  cat(sprintf("Subset remapping benchmark (300000 sources, 400 splits, keep 150): %.3fs -> %.3fs (%.1fx).\n",
              times[1],times[2],times[1]/times[2]))
})
