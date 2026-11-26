source("scripts/plot_nz_diagnostics.R")

work <- tempfile("nz-diagnostics-")
dir.create(work)
on.exit_cleanup <- function() unlink(work, recursive=TRUE)
checks <- 0L
check <- function(name, expression) {
  force(expression)
  checks <<- checks+1L
  cat("PASS:", name, "\n")
}
fails <- function(expression, pattern) {
  result <- tryCatch({force(expression); NULL}, error=function(error) conditionMessage(error))
  stopifnot(!is.null(result), grepl(pattern, result))
}
catalogue <- function(name, data) {
  file <- file.path(work, paste0(name, ".cat"))
  helpRfuncs::write.file(file=file, cat=data)
  file
}
case_catalogue <- function(name, data) {
  names(data) <- ifelse(names(data)=="SeqNr", "SeqNr", toupper(names(data)))
  catalogue(name, data)
}
render <- function(kind, input, ...) {
  args <- c(list(kind=kind, input=input, output=tempfile(tmpdir=work,fileext=".pdf"),
                 title=paste("Synthetic", kind)), list(...))
  on.exit(unlink(args$output))
  result <- run_nz_diagnostic(args)
  stopifnot(file.info(args$output)$size>1000)
  stopifnot(file.copy(args$output,file.path(work,paste0(kind,".pdf")),overwrite=TRUE))
  result
}

tryCatch({
  set.seed(31)
  features <- matrix(rnorm(300), ncol=3)
  colnames(features) <- c("FLUX_VIS_TOTAL", "FLUX_G_EXT_DECAM_TOTAL", "FLUX_R_EXT_DECAM_TOTAL")
  train.som <- kohonen::som(features, grid=kohonen::somgrid(3,2,topo="hexagonal"),
                           rlen=10, keep.data=TRUE)
  model <- file.path(work, "som.Rdata")
  save(train.som, file=model)
  source_data <- data.frame(SeqNr=1:30, f1=1:30, f2=seq(.5,15,.5),
                            z=seq(.1,1.5,length.out=30), mag=seq(19,25,length.out=30),
                            PriorWeight=c(0,rep(1/29,29)), label=rep(1:3,10),
                            ra=rep(c(359.8,359.9,.1,.2,.3),6), dec=seq(-2,2,length.out=30))
  original <- catalogue("source", source_data)
  noisy <- catalogue("source_r1", transform(source_data, g1=f1+.1, g2=f2-.2))
  assigned <- catalogue("assigned", transform(source_data, cellID=rep(1:6,5), groupID=rep(1:3,10)))
  bins <- catalogue("source_bins", data.frame(SeqNr=1:30, spatial_bins=rep(0:2,10)))
  labels <- catalogue("labels", transform(source_data, label=c(NA, label[-1])))
  matched <- catalogue("matched", data.frame(
    SeqNr=1:30, f1=source_data$f1+.1, f1_data=source_data$f1,
    sim_f2=source_data$f2+.2, f2=source_data$f2,
    z=source_data$z+.01, z_data=source_data$z, idx_match=rep(0:14,2),
    match_dist=seq(0,.1,length.out=30), n_neigh=1000L, z_range=.05))
  all_inputs <- c(original, noisy, assigned, bins, labels, matched, model)
  hashes <- tools::md5sum(all_inputs)
  seed <- .Random.seed

  check("selective real LDAC reads", {
    data <- diagnostic_columns(original, c("f1","z"))
    stopifnot(identical(names(data), c("f1","z","SeqNr")), nrow(data)==30)
  })
  check("case-insensitive reads retain requested aliases", {
    data <- diagnostic_columns(original,c("F1","f1","Z","seqnr"))
    stopifnot(identical(names(data),c("F1","f1","Z","seqnr","SeqNr")),
              identical(data$F1,data$f1), identical(data$seqnr,data$SeqNr),
              identical(diagnostic_numeric(data,"F1"),source_data$f1))
  })
  check("case-insensitive matching is exact-first and rejects ambiguity", {
    stopifnot(identical(diagnostic_column_indices("FOO",c("Foo","FOO"),"fixture"),2L))
    fails(diagnostic_column_indices("fOo",c("Foo","FOO"),"fixture"),"Ambiguous case-insensitive")
    fails(diagnostic_column_indices("absent",c("Foo","FOO"),"fixture"),"Missing columns")
  })
  check("mixed-case sequence columns still enforce row alignment", {
    file <- file.path(work,"sequence_case.txt")
    helpRfuncs::write.file(file=file,cat=data.frame(SEQNR=source_data$SeqNr,FLUX=source_data$f1))
    data <- diagnostic_columns(file,"flux")
    stopifnot(identical(names(data),c("flux","SeqNr")))
    diagnostic_align(source_data,data)
    helpRfuncs::write.file(file=file,cat=data.frame(SEQNR=rev(source_data$SeqNr),FLUX=source_data$f1))
    fails(diagnostic_align(source_data,diagnostic_columns(file,"flux")),"ordering")
  })
  check("trained hexagonal SOM and codebook panels", render("som_training", model))
  check("unit and clustered group assignment", render("som_assignment", assigned, som=model))
  check("native SOM maps restore margins for mixed diagnostic panels", {
    output <- tempfile(tmpdir=work,fileext=".pdf")
    pdf(output)
    par(mar=c(6,5,3.5,1))
    margins <- par("mar")
    diagnostic_som_map(train.som,1:6,"Unit property")
    stopifnot(identical(margins,par("mar")))
    dev.off()
    unlink(output)
  })
  check("full-pair noise moments", {
    statistics <- render("noise", noisy, reference=original, infilt=c("f1","f2"),
                          outfilt=c("g1","g2"), stdev=c(.1,.2), sys_stdev=c(0,0))
    stopifnot(all(statistics[,"valid"]==30),
              max(abs(statistics[,"rms"]-c(.1,.2)))<1e-12)
  })
  check("packed feature and numeric lists", {
    statistics <- render("noise",noisy,reference=original,infilt="f1 f2",outfilt="g1 g2",
                         stdev="0.1 0.2",sys_stdev="0 0")
    stopifnot(max(abs(statistics[,"rms"]-c(.1,.2)))<1e-12)
  })
  check("noise producer integration with zero noise", {
    status <- system2(file.path(R.home("bin"), "Rscript"), c(
      "scripts/apply_noise_realisations.R", "--input", original,
      "--infilt", "f1", "f2", "--outfilt", "g1", "g2", "--stdev", "0", "0",
      "--sys_stdev", "0", "0", "--nrealisation", "1",
      "--outbase", file.path(work,"zero"), "--outext", "cat"),
      stdout=file.path(work,"noise.log"), stderr=file.path(work,"noise.log"))
    if (status!=0) stop(paste(readLines(file.path(work,"noise.log")),collapse="\n"))
    statistics <- render("noise", file.path(work,"zero_r1.cat"), reference=original,
                          infilt=c("f1","f2"), outfilt=c("g1","g2"),
                          stdev=c(0,0), sys_stdev=c(0,0))
    stopifnot(all(statistics[,"rms"]==0))
  })
  check("RA-wrap and full-count split summaries", {
    stopifnot(diff(range(diagnostic_wrapped_ra(source_data$ra)))<1)
    render("spatial", bins, reference=original, ra="ra", dec="dec")
  })
  check("numeric label matching without invented pair IDs", {
    render("label_match", labels, reference=original, label="label", features=c("f1","f2"))
  })
  check("categorical matching labels", {
    before <- catalogue("string_basis", transform(source_data,label=as.character(label)))
    after <- catalogue("string_target", transform(source_data,label=c("",as.character(label[-1]))))
    render("label_match", after, reference=before, label="label", features="f1")
  })
  check("galselect stored metadata and collision-aware cloned pairs", {
    render("simulation_match", matched, z="z", sim_z="z",
           data_features=c("f1","f2"), sim_features=c("f1","sim_f2"))
  })
  check("prior volume diagnostics", render("prior_weights", original, z="z", mag="mag"))
  check("case-insensitive catalogue plotting and fixed metadata columns", {
    upper_source <- case_catalogue("upper_source",source_data)
    upper_noise <- case_catalogue("upper_noise",helpRfuncs::read.file(noisy))
    upper_assigned <- case_catalogue("upper_assigned",helpRfuncs::read.file(assigned))
    upper_bins <- case_catalogue("upper_bins",helpRfuncs::read.file(bins))
    upper_labels <- case_catalogue("upper_labels",helpRfuncs::read.file(labels))
    render("som_assignment",upper_assigned,som=model)
    statistics <- render("noise",upper_noise,reference=upper_source,infilt=c("f1","F2"),
                         outfilt=c("g1","G2"),stdev=c(.1,.2),sys_stdev=c(0,0))
    stopifnot(max(abs(statistics[,"rms"]-c(.1,.2)))<1e-12)
    render("spatial",upper_bins,reference=upper_source,ra="Ra",dec="deC")
    render("label_match",upper_labels,reference=upper_source,label="LaBeL",features=c("f1","F2"))
    render("prior_weights",upper_source,z="z",mag="mAg",original_weight="priorweight")
  })
  check("mixed-case cloned simulation columns use the data values, not native simulation values", {
    upper_match <- case_catalogue("upper_match",helpRfuncs::read.file(matched))
    case_matched_z <- NULL
    trace("diagnostic_scatter",tracer=quote({
      if (title=="Matched redshifts") case_matched_z <<- x
    }),print=FALSE)
    tryCatch({
      render("simulation_match",upper_match,z="z",sim_z="Z",
             data_features=c("f1","f2"),sim_features=c("F1","sim_F2"))
    },finally=untrace("diagnostic_scatter"))
    stopifnot(max(abs(case_matched_z-source_data$z))<1e-12)
  })

  wide <- catalogue("wide", data.frame(SeqNr=11:14, groupID=c(1,2,3,1), w=c(1,2,4,3)))
  spec <- catalogue("spec", data.frame(SeqNr=1:2, groupID=1:2, z=c(.3,.9), PriorWeight=c(1,3)))
  transfer <- file.path(work,"transfer.txt")
  helpRfuncs::write.file(file=transfer, cat=matrix(c(2,0,0,3,0,0),2,3))
  weighted <- file.path(work,"weighted.cat")
  gold <- file.path(work,"gold.cat")
  check("2SOM producer integration and exact calibrated-weight semantics", {
    log <- file.path(work,"weights.log")
    status <- system2(file.path(R.home("bin"), "Rscript"), c(
      "scripts/compute_2SOM_nz_weights_weighted.R", "--wide", wide, "--spec", spec,
      "--transfer", transfer, "--wide.weight", "w", "--spec.weight", "PriorWeight",
      "--wide.output", gold, "--output", weighted), stdout=log, stderr=log)
    if (status!=0) stop(paste(readLines(log),collapse="\n"))
    # The processing wrapper merges only SOMweight back into the complete source.
    complete <- as.data.frame(helpRfuncs::read.file(spec))
    result <- as.data.frame(helpRfuncs::read.file(weighted))
    diagnostic_align(complete,result)
    complete$SOMweight <- result$SOMweight
    helpRfuncs::write.file(file=weighted,cat=complete)
    summary <- render("som_weights", weighted, reference=wide, wide=gold, transfer=transfer,
                       z="z", original_weight="PriorWeight", weight="w")
    stopifnot(max(abs(summary$calibrated-c(4,2)))<1e-6,
              abs(summary$effective-1.8)<1e-6,
              identical(summary$supported,c(TRUE,TRUE,FALSE)))
  })
  check("unit original wide weights use the producer's SOMweight mask", {
    unit_gold <- catalogue("unit_gold", data.frame(SeqNr=11:14,groupID=c(1,2,3,1),SOMweight=c(1,1,0,1)))
    render("som_weights", weighted, reference=wide, wide=unit_gold, transfer=transfer,
           z="z", original_weight="PriorWeight")
  })
  check("case-insensitive calibration weights and group IDs", {
    upper_spec <- case_catalogue("upper_weighted",helpRfuncs::read.file(weighted))
    upper_wide <- case_catalogue("upper_wide",helpRfuncs::read.file(wide))
    upper_gold <- case_catalogue("upper_gold",helpRfuncs::read.file(gold))
    summary <- render("som_weights",upper_spec,reference=upper_wide,wide=upper_gold,
                       transfer=transfer,z="z",original_weight="priorweight",weight="w")
    stopifnot(max(abs(summary$calibrated-c(4,2)))<1e-6,
              identical(summary$supported,c(TRUE,TRUE,FALSE)))
  })
  check("unsupported wide-cell failures are explicit", {
    broken <- catalogue("broken_gold", data.frame(SeqNr=11:14,groupID=c(1,2,3,1),w=c(1,2,4,3)))
    fails(render("som_weights", weighted, reference=wide, wide=broken, transfer=transfer,
                 z="z", original_weight="PriorWeight", weight="w"), "Unsupported wide")
  })
  check("supported wide-cell weights must remain intact", {
    broken <- catalogue("broken_retained",data.frame(SeqNr=11:14,groupID=c(1,2,3,1),w=0))
    fails(render("som_weights",weighted,reference=wide,wide=broken,transfer=transfer,z="z",
                 original_weight="PriorWeight",weight="w"),"Supported wide-cell")
  })
  bias <- file.path(work,"bias.txt")
  covariance <- file.path(work,"covariance.txt")
  uncorrelated <- file.path(work,"uncorrelated.txt")
  write(c(.01,-.02), bias)
  write.table(matrix(c(.01,.002,.002,.02),2,2), covariance, row.names=FALSE,col.names=FALSE)
  write(c(.1,-.15), uncorrelated)
  check("input n(z) covariance/correlation and whitened means", {
    render("nz_priors",bias,covariance=covariance,uncorrelated=uncorrelated)
  })
  check("zero-variance priors have undefined grey correlations", {
    write.table(matrix(0,2,2), covariance,row.names=FALSE,col.names=FALSE)
    render("nz_priors",bias,covariance=covariance,uncorrelated=uncorrelated)
  })
  check("single-bin prior matrices", {
    single_bias <- file.path(work,"single_bias.txt")
    single_cov <- file.path(work,"single_cov.txt")
    single_uncorr <- file.path(work,"single_uncorr.txt")
    write(.01,single_bias)
    write(.001,single_cov)
    write(.1,single_uncorr)
    render("nz_priors",single_bias,covariance=single_cov,uncorrelated=single_uncorr)
  })
  check("all-zero prior weights do not invent a calibrated density", {
    zero <- catalogue("zero_prior",transform(source_data,PriorWeight=0))
    render("prior_weights",zero,z="z",mag="mag")
  })
  check("empty catalogue diagnostics", {
    empty <- file.path(work,"empty.txt")
    writeLines("SeqNr cellID groupID", empty)
    render("som_assignment",empty,som=model)
  })
  check("constant codebook and missing optional training metadata", {
    train.som$codes[[1]][,] <- 1
    train.som$unit.classif <- NULL
    train.som$changes <- NULL
    constant <- file.path(work,"constant.Rdata")
    save(train.som,file=constant)
    render("som_training",constant)
  })
  check("invalid columns, weights, IDs and alignment fail", {
    fails(diagnostic_columns(original,"absent"),"Missing columns")
    fails(diagnostic_weights(data.frame(w=-1),"w"),"non-negative")
    stopifnot(diagnostic_weights(data.frame(w=NA_real_),"w")==0)
    fails(diagnostic_ids(c(1,7),6,"cellID"),"Out-of-range")
    fails(diagnostic_align(data.frame(SeqNr=1:3),data.frame(SeqNr=3:1)),"ordering")
    diagnostic_align(data.frame(SeqNr=1:3),data.frame(SeqNr=as.numeric(1:3)))
    fails(render("noise",noisy,reference=original,infilt=c("f1","f2"),outfilt="g1",
                 stdev=.1,sys_stdev=0),"equal lengths")
  })
  check("inputs and plotting RNG state are unchanged", {
    stopifnot(identical(hashes,tools::md5sum(all_inputs)),identical(seed,.Random.seed))
  })
  check("actual CLI argument parsing", {
    log <- file.path(work,"cli.log")
    cases <- list(
      som_training=list(input=model),
      som_assignment=list(input=assigned,som=model),
      noise=list(input=noisy,reference=original,infilt=c("f1","f2"),outfilt=c("g1","g2"),
                 stdev=c(.1,.2),sys_stdev=c(0,0)),
      spatial=list(input=bins,reference=original,ra="ra",dec="dec"),
      label_match=list(input=labels,reference=original,label="label",features=c("f1","f2")),
      simulation_match=list(input=matched,z="z",sim_z="z",data_features=c("f1","f2"),
                            sim_features=c("f1","sim_f2")),
      prior_weights=list(input=original,z="z",mag="mag"),
      som_weights=list(input=weighted,reference=wide,wide=gold,transfer=transfer,z="z",
                       original_weight="PriorWeight",weight="w"),
      nz_priors=list(input=bias,covariance=covariance,uncorrelated=uncorrelated))
    for (kind in names(cases)) {
      output <- file.path(work,paste0("cli_",kind,".pdf"))
      options <- unlist(lapply(names(cases[[kind]]),function(name) {
        c(paste0("--",name),as.character(cases[[kind]][[name]]))
      }),use.names=FALSE)
      status <- system2(file.path(R.home("bin"),"Rscript"), c(
        "scripts/plot_nz_diagnostics.R","--kind",kind,"--output",output,options),
        stdout=log,stderr=log)
      if (status!=0) stop(paste(readLines(log),collapse="\n"))
      stopifnot(file.info(output)$size>1000)
    }
  })
  preview <- Sys.getenv("NZ_DIAGNOSTIC_PREVIEW_DIR")
  if (nzchar(preview)) {
    dir.create(preview,recursive=TRUE,showWarnings=FALSE)
    plots <- list.files(work,pattern="\\.pdf$",full.names=TRUE)
    stopifnot(all(file.copy(plots,preview,overwrite=TRUE)))
  }
  cat(checks,"Nz diagnostic checks passed\n")
}, finally=on.exit_cleanup())
