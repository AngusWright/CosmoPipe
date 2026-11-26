# Run from the repository root with Rscript tests/test_compute_2SOM_nz_weights_weighted.R.

local({
  directory<-tempfile("weighted-2som-tests-")
  dir.create(directory)
  on.exit(unlink(directory,recursive=TRUE))
  rscript<-file.path(R.home("bin"),"Rscript")
  script<-"scripts/compute_2SOM_nz_weights_weighted.R"
  cases<-0L

  check<-function(spec,wide,transfer,spec_weight="calib",wide_weight="weight",
                  error=NULL,extra=list(),write_wide=TRUE,input_format="cat",
                  extension="OBJECTS",overwrite_input=FALSE,short_weights=FALSE) {
    cases<<-cases+1L
    work<-file.path(directory,as.character(cases))
    dir.create(work)
    spec_file<-file.path(work,paste0("spec.",input_format))
    wide_file<-file.path(work,paste0("wide.",input_format))
    transfer_file<-file.path(work,"transfer.txt")
    if (input_format=="fits") {
      helpRfuncs::write.file(spec,file=spec_file,extname=extension)
      helpRfuncs::write.file(wide,file=wide_file,extname=extension)
    } else {
      helpRfuncs::write.file(spec,file=spec_file)
      helpRfuncs::write.file(wide,file=wide_file)
    }
    helpRfuncs::write.file(transfer,file=transfer_file)
    original_spec<-readBin(spec_file,"raw",n=file.size(spec_file))
    original_wide<-readBin(wide_file,"raw",n=file.size(wide_file))
    output<-file.path(work,"spec_output.cat")
    wide_output<-file.path(work,"wide_output.cat")
    options<-list(spec=spec_file,wide=wide_file,transfer=transfer_file,output=output,
                  nthread=1,extname=extension)
    if (!is.null(spec_weight)) options$spec.weight<-spec_weight
    if (!is.null(wide_weight)) options$wide.weight<-wide_weight
    if (write_wide) options$wide.output<-wide_output
    if (overwrite_input) options$output<-spec_file
    options[names(extra)]<-extra
    arguments<-unlist(lapply(names(options),function(name) {
      flag<-if (short_weights && name=="spec.weight") "-sw" else
        if (short_weights && name=="wide.weight") "-ww" else paste0("--",name)
      c(flag,shQuote(as.character(options[[name]])))
    }),use.names=FALSE)
    log<-file.path(work,"run.log")
    status<-system2(rscript,c("--vanilla",shQuote(script),arguments),stdout=log,stderr=log)
    messages<-paste(readLines(log,warn=FALSE),collapse="\n")
    if (!is.null(error)) {
      if (status==0 || !grepl(error,messages,fixed=TRUE)) stop(messages)
      stopifnot(!file.exists(output),!file.exists(wide_output))
      return(invisible(NULL))
    }
    if (status!=0) stop(messages)
    result<-helpRfuncs::read.file(output)
    stopifnot(all(c("OBJECTS","FIELDS") %in% Rfits::Rfits_extnames(output)))
    spec_column<-if (is.null(spec_weight) || spec_weight=="") NULL else
      names(spec)[match(tolower(spec_weight),tolower(names(spec)))]
    wide_column<-if (is.null(wide_weight) || wide_weight=="") NULL else
      names(wide)[match(tolower(wide_weight),tolower(names(wide)))]
    sw<-if (is.null(spec_column)) rep(1,nrow(spec)) else spec[[spec_column]]
    ww<-if (is.null(wide_column)) rep(1,nrow(wide)) else wide[[wide_column]]
    deep_sum<-vapply(seq_len(nrow(transfer)),function(cell) sum(sw[spec$groupID==cell],na.rm=TRUE),numeric(1))
    wide_sum<-vapply(seq_len(ncol(transfer)),function(cell) sum(ww[wide$groupID==cell],na.rm=TRUE),numeric(1))
    usable<-vapply(seq_len(ncol(transfer)),function(cell) any(transfer[deep_sum>0,cell]>0),logical(1))
    expected<-numeric(nrow(transfer))
    for (deep in seq_len(nrow(transfer))) {
      if (deep_sum[deep]==0) next
      for (cell in seq_len(ncol(transfer))) {
        total<-sum(transfer[,cell])
        if (usable[cell] && total>0) expected[deep]<-expected[deep]+transfer[deep,cell]/total*wide_sum[cell]/deep_sum[deep]
      }
    }
    stopifnot(isTRUE(all.equal(as.numeric(result$SOMweight),expected[spec$groupID],tolerance=1e-12)))
    if (write_wide) {
      masked<-helpRfuncs::read.file(wide_output)
      original<-if (input_format=="fits") {
        helpRfuncs::read.file(wide_file,extname=extension)
      } else {
        helpRfuncs::read.file(wide_file)
      }
      stopifnot(all(c("OBJECTS","FIELDS") %in% Rfits::Rfits_extnames(wide_output)))
      mask<-usable[wide$groupID]
      if (is.null(wide_column)) {
        stopifnot(identical(as.numeric(masked$SOMweight),as.numeric(mask)))
      } else {
        expected_weight<-original[[wide_column]]
        expected_weight[!mask]<-0
        stopifnot(identical(masked[[wide_column]],expected_weight))
      }
      for (column in setdiff(names(original),wide_column)) {
        stopifnot(identical(masked[[column]],original[[column]]))
      }
    }
    stopifnot(identical(readBin(spec_file,"raw",n=file.size(spec_file)),original_spec),
              identical(readBin(wide_file,"raw",n=file.size(wide_file)),original_wide))
    invisible(result)
  }

  spec<-data.frame(groupID=c(1L,1L,2L,3L),calib=c(1,3,2,0),payload=11:14)
  wide<-data.frame(groupID=rep(1:4,each=2),weight=seq_len(8)/2,payload=letters[1:8])
  transfer<-matrix(c(3,1,0,0, 0,0,4,0, 0,0,0,0, 1,0,4,0),nrow=4)
  # Cells 2 and 3 have no usable spectra; cell 4 has partial support and stays usable.
  check(spec,wide,transfer)
  check(spec,wide,transfer,short_weights=TRUE)
  check(spec,wide,transfer,spec_weight="CALIB",wide_weight="WEIGHT")
  check(spec,wide,transfer,spec_weight=NULL,wide_weight=NULL)
  check(spec,wide,transfer,spec_weight="",wide_weight="")
  check(spec,wide,transfer,spec_weight=NULL)
  check(spec,wide,transfer,wide_weight=NULL)
  check(spec,wide,transfer,write_wide=FALSE)
  check(spec,wide,transfer,input_format="fits",extension="CUSTOM")
  check(spec,wide,transfer,input_format="txt")
  missing_spec<-spec
  missing_spec$calib[1]<-NA_real_
  check(missing_spec,wide,transfer,input_format="txt")
  check(transform(spec,calib=0),wide,transfer)
  check(spec,wide,transfer*0)
  set.seed(2047)
  check(data.frame(groupID=sample.int(12,300,replace=TRUE),calib=runif(300)),
        data.frame(groupID=sample.int(8,600,replace=TRUE),weight=runif(600)),
        matrix(sample(0:10,96,replace=TRUE),nrow=12))
  check(spec,wide,transfer,spec_weight="absent",error="no unique case-insensitive match")
  ambiguous<-spec
  ambiguous$CALIB<-ambiguous$calib
  check(ambiguous,wide,transfer,spec_weight="CaLiB",error="no unique case-insensitive match")
  check(spec,wide[,c("weight","payload")],transfer,error="wide catalogue")
  check(transform(spec,groupID=0L),wide,transfer,error="spec groupID")
  check(spec,transform(wide,groupID=5L),transfer,error="wide groupID")
  check(transform(spec,calib=-1),wide,transfer,error="spec weights")
  check(spec,transform(wide,weight=-1),transfer,error="wide weights")
  check(spec,wide,-transfer,error="finite non-negative counts")
  check(spec,wide,transfer+Inf,error="finite non-negative counts")
  check(spec,wide,transfer*NA_real_,error="finite non-negative counts")
  check(spec,transform(wide,groupID=1.5),transfer,error="wide groupID")
  check(spec,transform(wide,weight=Inf),transfer,input_format="txt",error="wide weights")
  check(spec,wide,transfer,extra=list(nthread=0),error="nthread")
  check(spec,wide,transfer,overwrite_input=TRUE,error="output paths must differ")
  cat(cases,"weighted 2SOM catalogue and numerical-reference cases passed.\n")
})
