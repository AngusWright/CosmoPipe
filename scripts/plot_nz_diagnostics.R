library(argparser)

diagnostic_option <- function(args, name, required=TRUE) {
  value <- args[[name]]
  missing <- is.null(value) || !length(value) || all(is.na(value)) ||
    (is.character(value) && !any(nzchar(value)))
  if (missing && required) stop(paste0("--", name, " is required"))
  if (missing) return(NULL)
  value
}

diagnostic_vector <- function(args, name) {
  values <- unlist(strsplit(trimws(as.character(diagnostic_option(args, name))),
                            "[[:space:]]+"), use.names=FALSE)
  if (!length(values) || any(!nzchar(values))) stop(paste("Empty argument list:", name))
  values
}

diagnostic_column_indices <- function(columns, available, file) {
  if (anyDuplicated(available)) stop(paste("Duplicate column names in", file))
  indices <- match(columns, available)
  absent <- columns[!tolower(columns) %in% tolower(available)]
  if (length(absent)) stop(paste("Missing columns in", file, ":", paste(absent, collapse=", ")))
  for (i in which(is.na(indices))) {
    matches <- which(tolower(available)==tolower(columns[i]))
    if (length(matches)!=1L) {
      stop(paste("Ambiguous case-insensitive column", columns[i], "in", file, ":",
                 paste(available[matches], collapse=", ")))
    }
    indices[i] <- matches
  }
  indices
}

diagnostic_columns <- function(file, columns) {
  if (!file.exists(file)) stop(paste("Missing catalogue:", file))
  available <- helpRfuncs::read.colnames(file)
  columns <- unique(c(columns, if ("seqnr" %in% tolower(available)) "SeqNr"))
  actual <- available[diagnostic_column_indices(columns, available, file)]
  result <- as.data.frame(helpRfuncs::read.file(file, cols=unique(actual), ldacsafe=FALSE))
  if (!all(tolower(actual) %in% tolower(names(result)))) {
    stop(paste("Catalogue reader omitted requested columns:", file))
  }
  result <- result[, diagnostic_column_indices(actual, names(result), file), drop=FALSE]
  names(result) <- columns
  result
}

diagnostic_numeric <- function(data, column) {
  value <- data[[column]]
  if (is.logical(value) && all(is.na(value))) return(as.numeric(value))
  if (!is.numeric(value)) stop(paste("Expected a numeric column:", column))
  value
}

diagnostic_weights <- function(data, column=NULL) {
  if (is.null(column)) return(rep(1, nrow(data)))
  value <- diagnostic_numeric(data, column)
  if (any(is.infinite(value) | value<0, na.rm=TRUE)) stop(paste("Weights must be finite and non-negative:", column))
  if (anyNA(value)) {
    warning(paste("Missing weights contribute zero to diagnostic sums:", column))
    value[is.na(value)] <- 0
  }
  value
}

diagnostic_align <- function(before, after) {
  if (nrow(before)!=nrow(after)) stop("Before/after catalogues have different row counts")
  if ("SeqNr" %in% names(before) && "SeqNr" %in% names(after)) {
    if (anyNA(before$SeqNr) || anyNA(after$SeqNr) ||
        !isTRUE(all.equal(before$SeqNr, after$SeqNr, check.attributes=FALSE, tolerance=0))) {
      stop("Before/after SeqNr ordering differs")
    }
  } else {
    warning("No common SeqNr: comparison relies on the producer's row-order contract")
  }
}

diagnostic_sample <- function(n, maximum=10000L) {
  if (!n) return(integer())
  unique(as.integer(round(seq(1, n, length.out=min(n, maximum)))))
}

diagnostic_empty <- function(title, message) {
  plot.new()
  title(main=title)
  text(0.5, 0.5, message, cex=0.9)
}

diagnostic_hist <- function(values, title, xlab, ylab="Sources") {
  total <- length(values)
  values <- values[is.finite(values)]
  if (!length(values)) return(diagnostic_empty(title, paste("No finite values out of", total)))
  if (all(values==values[1])) {
    magicaxis::magplot(values[1], length(values), type="h", lwd=3, col="#2166AC",
                      xlim=values[1]+c(-1,1)*max(abs(values[1])*.1,.1),
                      ylim=c(0,length(values)*1.1), xlab=xlab, ylab=ylab,
                      main=title, grid=FALSE)
    mtext(sprintf("%s / %s finite entries", length(values), total), side=3, line=.1, cex=.7)
    return(invisible())
  }
  h <- hist(values, breaks=40, plot=FALSE)
  magicaxis::magplot(h$mids, h$counts, type="h", lwd=3, col="#2166AC",
                    xlab=xlab, ylab=ylab, main=title, grid=FALSE)
  mtext(sprintf("%s / %s finite entries", length(values), total), side=3, line=.1, cex=.7)
}

diagnostic_scatter <- function(x, y, title, xlab, ylab, colour="#2166AC") {
  valid <- is.finite(x) & is.finite(y)
  selected <- which(valid)[diagnostic_sample(sum(valid))]
  if (!length(selected)) return(diagnostic_empty(title, "No finite pairs"))
  magicaxis::magplot(x[selected], y[selected], pch=16,
                    cex=if (length(selected)<=1000) 0.6 else 0.35,
                    col=adjustcolor(colour, alpha.f=if (length(selected)<=1000) 0.7 else 0.35), grid=FALSE,
                    xlab=xlab, ylab=ylab, main=title)
  mtext(sprintf("%s finite pairs; %s plotted", sum(valid), length(selected)),
        side=3, line=0.1, cex=0.7)
}

diagnostic_bars <- function(values, labels, title, ylab, colour="#2166AC", xlab="") {
  if (!length(values)) return(diagnostic_empty(title, "No sources"))
  positions <- barplot(values, names.arg=labels, col=colour, border=NA,
                       axes=FALSE, las=2, main=title, ylab=ylab, xlab=xlab,
                       ylim=c(0, max(values,1)*1.1))
  magicaxis::magaxis(side=2)
  invisible(positions)
}

diagnostic_integer_plot <- function(x, y, heading, xlab, ylab, ...) {
  magicaxis::magplot(x, y, main=heading, side=2, xlab="", ylab="", grid=FALSE, ...)
  ticks <- sort(unique(x))
  if (length(ticks)>12) {
    ticks <- unique(round(pretty(range(x), n=6)))
    ticks <- ticks[ticks>=min(x) & ticks<=max(x)]
  }
  axis(1, at=ticks, labels=ticks)
  mtext(xlab, side=1, line=3)
  mtext(ylab, side=2, line=3.2)
}

diagnostic_nz <- function(z, before, after, labels=c("Before", "Calibrated"),
                          heading="Before / calibrated redshift", xlab="Redshift") {
  valid <- is.finite(z)
  if (!any(valid)) return(diagnostic_empty("Redshift distributions", "No finite redshifts"))
  h <- hist(z[valid], breaks=40, plot=FALSE)
  bins <- findInterval(z[valid], h$breaks, rightmost.closed=TRUE, all.inside=TRUE)
  curves <- lapply(list(before[valid], after[valid]), function(w) {
    if (!sum(w)) return(NULL)
    totals <- rowsum(w/max(w), bins, reorder=FALSE)
    result <- numeric(length(h$counts))
    result[as.integer(rownames(totals))] <- totals[,1]
    result/sum(result)/diff(h$breaks)
  })
  if (all(vapply(curves, is.null, logical(1)))) {
    return(diagnostic_empty("Redshift distributions", "Both weight totals are zero"))
  }
  peak <- max(unlist(curves))
  magicaxis::magplot(h$mids, rep(0, length(h$mids)), type="n", grid=FALSE,
                    ylim=c(0, peak*1.1), xlab=xlab, ylab="Normalised density",
                    main=heading)
  colours <- c("#666666", "#B2182B")
  for (i in seq_along(curves)) if (!is.null(curves[[i]])) {
    lines(h$mids, curves[[i]], col=colours[i], lwd=2)
  }
  labels[vapply(curves, is.null, logical(1))] <- paste0(labels[vapply(curves, is.null, logical(1))], " (zero total)")
  legend("topright", labels, col=colours, lty=1, bty="n", cex=0.8)
  mtext(sprintf("%s / %s finite redshifts", sum(valid), length(valid)),
        side=3, line=.1, cex=.7)
}

diagnostic_som <- function(file) {
  if (!requireNamespace("kohonen", quietly=TRUE)) stop("kohonen is required to plot trained SOMs")
  environment <- new.env(parent=emptyenv())
  load(file, envir=environment)
  if (!exists("train.som", envir=environment, inherits=FALSE)) {
    stop("construct_som output must contain train.som")
  }
  som <- get("train.som", envir=environment)
  if (!inherits(som, "kohonen") || is.null(som$grid$pts)) stop("Invalid trained kohonen SOM")
  codes <- if (is.list(som$codes)) som$codes[[1]] else som$codes
  if (!is.matrix(codes) || !is.numeric(codes) || any(!is.finite(codes)) ||
      nrow(codes)!=nrow(som$grid$pts) || !nrow(codes)) stop("Invalid SOM codebook/grid")
  som
}

diagnostic_som_map <- function(som, values, title, logarithmic=FALSE) {
  margins <- par("mar")
  on.exit(par(mar=margins))
  if (length(values)!=nrow(som$grid$pts) || any(!is.finite(values))) stop("Invalid SOM property")
  mapped <- if (logarithmic) log10(1+values) else values
  limits <- range(mapped)
  palette <- hcl.colors(100, "Viridis")
  index <- if (diff(limits)==0) rep(50L, length(values)) else
    1L+as.integer(99*(mapped-limits[1])/diff(limits))
  colours <- palette[index]
  if (logarithmic) colours[values==0] <- "grey85"
  plot(som, type="mapping", classif=integer(), pchs=NA, bgcol=colours,
       main=" ", heatkey=FALSE, shape="straight", border=NA, keepMargins=TRUE)
  title(main=title, line=1, cex.main=0.9)
  key_colours <- if (diff(limits)==0) colours[1] else c(
    if (logarithmic && limits[1]==0) "grey85" else palette[1], palette[100])
  key_values <- if (diff(limits)==0) limits[1] else limits
  legend("bottomleft", legend=paste0(if (logarithmic) "log10(1+N): " else "",
                                   format(key_values, digits=3)),
         fill=key_colours, bty="n", cex=0.65)
}

diagnostic_ids <- function(ids, maximum, name, allow_zero=FALSE) {
  valid <- is.finite(ids) & ids>=if (allow_zero) 0 else 1
  if (any(ids[valid]!=floor(ids[valid]) | ids[valid]>maximum)) {
    stop(paste("Out-of-range or non-integer", name))
  }
  valid
}

plot_diagnostic_som_training <- function(args) {
  som <- diagnostic_som(diagnostic_option(args, "input"))
  codes <- if (is.list(som$codes)) som$codes[[1]] else som$codes
  units <- nrow(codes)
  if (!is.null(som$unit.classif)) {
    valid <- diagnostic_ids(som$unit.classif, units, "training cellID")
    occupation <- tabulate(som$unit.classif[valid], nbins=units)
    diagnostic_som_map(som, occupation, sprintf("Training occupancy: %s / %s cells", sum(occupation>0), units), TRUE)
  } else {
    warning("SOM has no stored training classifications")
    diagnostic_empty("Training occupancy", "Classifications not stored in this SOM")
  }
  changes <- som$changes
  if (!is.null(changes) && is.matrix(changes) && nrow(changes)>1 &&
      all(is.finite(changes)) &&
      (ncol(changes)==1 || all(apply(changes, 2, function(x) diff(range(x)))>0))) {
    margins <- par("mar")
    plot(som, type="changes", main="Training convergence", keepMargins=TRUE)
    par(mar=margins)
  } else {
    warning("SOM has no usable native training trace")
    diagnostic_empty("Training convergence", "Trace absent, constant multi-layer, or incomplete")
  }
  boxplot(codes, main="Codebook feature distributions", axes=FALSE, las=2, cex.axis=0.65)
  axis(1, at=seq_len(ncol(codes)), labels=if (is.null(colnames(codes))) seq_len(ncol(codes)) else colnames(codes),
       las=2, cex.axis=0.55)
  magicaxis::magaxis(side=2)
  diagnostic_hist(if (is.null(som$distances)) numeric() else som$distances,
                  "Stored training distances", "Distance to assigned unit", "Stored distances")
  for (i in seq_len(ncol(codes))) {
    name <- if (is.null(colnames(codes))) paste("Feature", i) else colnames(codes)[i]
    diagnostic_som_map(som, codes[,i], paste("Codebook:", name))
  }
}

plot_diagnostic_som_assignment <- function(args) {
  som <- diagnostic_som(diagnostic_option(args, "som"))
  data <- diagnostic_columns(args$input, c("cellID", "groupID"))
  cells <- diagnostic_numeric(data, "cellID")
  groups <- diagnostic_numeric(data, "groupID")
  units <- nrow(som$grid$pts)
  valid <- diagnostic_ids(cells, units, "cellID")
  occupied <- tabulate(cells[valid], nbins=units)
  diagnostic_som_map(som, occupied, sprintf("Assigned occupancy: %s / %s cells", sum(occupied>0), units), TRUE)
  diagnostic_hist(log10(1+occupied), "Unit occupations (including empty)", "log10(1+N)", "SOM units")
  group_valid <- diagnostic_ids(groups, units, "groupID")
  counts <- table(groups[group_valid])
  if (length(counts)) {
    diagnostic_integer_plot(as.numeric(names(counts)), as.numeric(counts), "Group occupations",
                            "Group ID (non-spatial)", "Sources", type="h",
                            ylim=c(0,max(counts)*1.1))
  } else diagnostic_empty("Group occupations", "No assigned groups")
  diagnostic_bars(c(sum(valid), sum(!valid)), c("Assigned", "Unassigned"),
                  sprintf("Cell assignment: %s sources", nrow(data)), "Sources")
}

plot_diagnostic_noise <- function(args) {
  input_columns <- diagnostic_vector(args, "infilt")
  output_columns <- diagnostic_vector(args, "outfilt")
  sd <- as.numeric(diagnostic_vector(args, "stdev"))
  systematic <- as.numeric(diagnostic_vector(args, "sys_stdev"))
  nband <- length(input_columns)
  if (length(output_columns)!=nband || length(sd)!=nband || length(systematic)!=nband ||
      any(!is.finite(c(sd, systematic))) || any(c(sd, systematic)<0)) {
    stop("Noise feature and standard-deviation lists must have equal lengths and non-negative finite deviations")
  }
  before <- diagnostic_columns(diagnostic_option(args, "reference"), input_columns)
  after <- diagnostic_columns(args$input, output_columns)
  diagnostic_align(before, after)
  statistics <- lapply(seq_len(nband), function(i) {
    x <- diagnostic_numeric(before, input_columns[i])
    y <- diagnostic_numeric(after, output_columns[i])
    valid <- is.finite(x) & is.finite(y)
    delta <- y[valid]-x[valid]
    expected <- if (length(delta)) sqrt(sd[i]^2+systematic[i]^2*mean(x[valid]^2)) else NA_real_
    c(valid=sum(valid), mean=if (length(delta)) mean(delta) else NA_real_,
      rms=if (length(delta)) sqrt(mean(delta^2)) else NA_real_, expected=expected)
  })
  statistics <- do.call(rbind, statistics)
  diagnostic_bars(statistics[,"valid"], seq_len(nband), "Finite before/after pairs per band",
                  "Sources", xlab="Band index (named in per-band panels)")
  positions <- seq_len(nband)
  finite <- is.finite(statistics[,"mean"])
  if (any(finite)) {
    diagnostic_integer_plot(positions[finite], statistics[finite,"mean"], "Realised mean offsets",
                            "Band index", "Mean flux change", pch=16,
                            xlim=c(.5,nband+.5), ylim=range(0,statistics[finite,"mean"]))
    abline(h=0, lty=2, col="grey60")
  } else diagnostic_empty("Realised mean offsets", "No finite pairs")
  ratio <- statistics[,"rms"]/statistics[,"expected"]
  if (any(is.finite(ratio))) {
    diagnostic_integer_plot(positions[is.finite(ratio)], ratio[is.finite(ratio)], "Noise amplitude check",
                            "Band index", "Measured / expected RMS", pch=16,
                            xlim=c(.5,nband+.5), ylim=c(0,max(1,ratio[is.finite(ratio)])*1.1))
    abline(h=1, lty=2, col="grey60")
  } else diagnostic_empty("Noise amplitude check", "No non-zero expected noise")
  diagnostic_empty("Interpretation", paste(
    "All moments use full finite pairs.",
    "Scatter plots are deterministically subsampled.",
    "Systematic gain is shared across each realisation;",
    "expected RMS is an ensemble expectation.",
    "Zero-noise bands have no defined RMS ratio.", sep="\n"))
  for (i in seq_len(nband)) {
    x <- diagnostic_numeric(before, input_columns[i])
    y <- diagnostic_numeric(after, output_columns[i])
    diagnostic_scatter(x, y, paste("Band", i, ": before / noisy"), input_columns[i], output_columns[i])
    abline(a=0, b=1, col="#B2182B", lty=2)
    diagnostic_hist(y-x, paste("Band", i, ": flux change"), "Noisy - original flux")
  }
  invisible(statistics)
}

diagnostic_wrapped_ra <- function(ra) {
  valid <- is.finite(ra)
  if (!any(valid)) return(ra)
  sorted <- sort(unique(ra[valid]%%360))
  gaps <- diff(c(sorted, sorted[1]+360))
  origin <- sorted[which.max(gaps)%%length(sorted)+1L]
  result <- ra
  result[valid] <- (ra[valid]-origin)%%360+origin
  result
}

plot_diagnostic_spatial <- function(args) {
  coordinates <- c(diagnostic_option(args, "ra"), diagnostic_option(args, "dec"))
  before <- diagnostic_columns(diagnostic_option(args, "reference"), coordinates)
  bins <- diagnostic_columns(args$input, "spatial_bins")
  diagnostic_align(before, bins)
  id <- diagnostic_numeric(bins, "spatial_bins")
  if (any(!is.finite(id) | id<0 | id!=floor(id))) stop("Invalid retained spatial-bin IDs")
  x <- diagnostic_wrapped_ra(diagnostic_numeric(before, coordinates[1]))
  y <- diagnostic_numeric(before, coordinates[2])
  valid <- is.finite(x) & is.finite(y)
  if (any(abs(y[valid])>90)) stop("Declination must be within [-90, 90] degrees")
  counts <- table(id)
  observed <- sort(unique(id))
  colours <- hcl.colors(max(1,length(observed)), "Dark3")[seq_along(observed)]
  colours[observed==0] <- "grey75"
  selected <- which(valid)[diagnostic_sample(sum(valid))]
  if (length(selected)) {
    magicaxis::magplot(x[selected], y[selected], col=colours[match(id[selected],observed)], pch=16,
                      cex=if (length(selected)<=1000) 0.6 else 0.4,
                      grid=FALSE, xlab="RA (unwrapped degrees)", ylab="Dec (degrees)",
                      main="Retained and excluded footprints")
    mtext(sprintf("%s / %s finite positions plotted; not an equal-area projection",
                  length(selected), sum(valid)), side=3, line=0.1, cex=0.65)
  } else diagnostic_empty("Footprints", "No finite positions")
  labels <- ifelse(names(counts)=="0", "Excluded (all)", paste("Retained", names(counts)))
  diagnostic_bars(as.numeric(counts), labels, "Full source counts", "Sources", colour=colours)
  diagnostic_hist(as.numeric(counts[names(counts)!="0"]), "Retained split occupations",
                  "Sources per retained split", "Retained splits")
  diagnostic_empty("Selection summary", paste(
    sprintf("%s total; %s retained; %s excluded", length(id), sum(id>0), sum(id==0)),
    "Original discarded split IDs are not stored.",
    "Excluded sources are therefore shown together.", sep="\n"))
}

plot_diagnostic_label_match <- function(args) {
  label <- diagnostic_option(args, "label")
  features <- diagnostic_vector(args, "features")
  before <- diagnostic_columns(diagnostic_option(args, "reference"), c(label, features))
  after <- diagnostic_columns(args$input, c(label, features))
  assigned <- !is.na(after[[label]])
  if (is.numeric(after[[label]])) assigned <- assigned & is.finite(after[[label]]) else
    assigned <- assigned & nzchar(as.character(after[[label]]))
  diagnostic_bars(c(sum(assigned), sum(!assigned)), c("Label present", "Missing"),
                  "Inherited label availability", "Sources")
  if (is.numeric(before[[label]]) && is.numeric(after[[label]])) {
    diagnostic_nz(c(before[[label]], after[[label]]),
                  c(rep(1, nrow(before)), rep(0, nrow(after))),
                  c(rep(0, nrow(before)), as.numeric(assigned)),
                  labels=c("Basis", "Target"), heading="Basis / target labels", xlab=label)
    diagnostic_hist(before[[label]], "Basis label distribution", label)
  } else {
    diagnostic_bars(as.numeric(table(after[[label]][assigned])),
                    names(table(after[[label]][assigned])), "Target label counts", "Sources")
    diagnostic_bars(as.numeric(table(before[[label]])), names(table(before[[label]])),
                    "Basis label counts", "Sources")
  }
  diagnostic_empty("Interpretation", paste(
    sprintf("%s basis; %s target sources", nrow(before), nrow(after)),
    "Checks label availability and feature distributions.",
    "Pair IDs and matching distances are not stored.",
    "These plots do not reconstruct nearest-neighbour distances.", sep="\n"))
  for (feature in features) {
    diagnostic_hist(diagnostic_numeric(before, feature), paste("Basis:", feature), feature)
    diagnostic_hist(diagnostic_numeric(after, feature), paste("Target:", feature), feature)
  }
}

plot_diagnostic_simulation_match <- function(args) {
  features <- diagnostic_vector(args, "data_features")
  sim_features <- diagnostic_vector(args, "sim_features")
  z <- diagnostic_option(args, "z")
  sim_z <- diagnostic_option(args, "sim_z")
  if (length(features)!=length(sim_features)) stop("Data and simulation feature lists must have equal lengths")
  available <- helpRfuncs::read.colnames(args$input)
  cloned <- function(name) if (tolower(paste0(name, "_data")) %in% tolower(available)) paste0(name, "_data") else name
  clone_features <- vapply(features, cloned, character(1))
  clone_z <- cloned(z)
  data <- diagnostic_columns(args$input, c(clone_z, sim_z, clone_features, sim_features,
                                           "idx_match", "match_dist", "n_neigh", "z_range"))
  distance <- diagnostic_numeric(data, "match_dist")
  neighbours <- diagnostic_numeric(data, "n_neigh")
  index <- diagnostic_numeric(data, "idx_match")
  if (any(!is.finite(c(distance, neighbours, index))) ||
      any(distance<0 | neighbours<0 | index<0)) stop("Invalid stored matching metadata")
  diagnostic_hist(log10(1+distance), "Stored feature-space distances", "log10(1+match_dist)")
  diagnostic_scatter(diagnostic_numeric(data, clone_z), diagnostic_numeric(data, sim_z),
                     "Matched redshifts", paste("Cloned data:", z), paste("Simulation:", sim_z))
  abline(a=0, b=1, col="#B2182B", lty=2)
  diagnostic_hist(neighbours, "Available neighbours", "n_neigh")
  diagnostic_scatter(diagnostic_numeric(data, clone_z), diagnostic_numeric(data, "z_range"),
                     "Redshift matching windows", z, "z_range")
  mtext(sprintf("%s matches; %s unique simulation indices (reuse fraction %.3f)",
                length(index), length(unique(index)),
                if (length(index)) 1-length(unique(index))/length(index) else 0),
        side=1, outer=TRUE, line=0.2, cex=0.75)
  for (i in seq_along(features)) {
    x <- diagnostic_numeric(data, clone_features[i])
    y <- diagnostic_numeric(data, sim_features[i])
    diagnostic_scatter(x, y, paste("Matched feature", i), features[i], sim_features[i])
    abline(a=0, b=1, col="#B2182B", lty=2)
    diagnostic_hist(y-x, paste("Feature", i, ": paired residuals"), "Simulation - cloned data")
  }
}

plot_diagnostic_prior_weights <- function(args) {
  z <- diagnostic_option(args, "z")
  mag <- diagnostic_option(args, "mag")
  original <- diagnostic_option(args, "original_weight", FALSE)
  data <- diagnostic_columns(args$input, c(z, mag, "PriorWeight", original))
  w <- diagnostic_weights(data, "PriorWeight")
  old <- diagnostic_weights(data, original)
  diagnostic_hist(log10(w[w>0]), sprintf("PriorWeight: %s / %s positive", sum(w>0), length(w)), "log10(PriorWeight)")
  diagnostic_nz(diagnostic_numeric(data, z), old, w)
  diagnostic_scatter(diagnostic_numeric(data, z), w, "Prior weights versus redshift", z, "PriorWeight")
  diagnostic_scatter(diagnostic_numeric(data, mag), w, "Prior weights versus magnitude", mag, "PriorWeight")
}

plot_diagnostic_som_weights <- function(args) {
  z <- diagnostic_option(args, "z")
  original <- diagnostic_option(args, "original_weight", FALSE)
  wide_weight <- diagnostic_option(args, "weight", FALSE)
  spec <- diagnostic_columns(args$input, c(z, "groupID", "SOMweight", original))
  wide <- diagnostic_columns(diagnostic_option(args, "reference"), c("groupID", wide_weight))
  output_weight <- if (is.null(wide_weight)) "SOMweight" else wide_weight
  gold <- diagnostic_columns(diagnostic_option(args, "wide"), c("groupID", output_weight))
  diagnostic_align(wide, gold)
  if (!isTRUE(all.equal(wide$groupID, gold$groupID, check.attributes=FALSE, tolerance=0))) {
    stop("Wide group IDs changed during weight masking")
  }
  factor <- diagnostic_weights(spec, "SOMweight")
  old <- diagnostic_weights(spec, original)
  w <- factor*old
  if (any(!is.finite(w))) stop("Combined spec calibration weights overflowed")
  before <- diagnostic_weights(wide, wide_weight)
  after <- diagnostic_weights(gold, output_weight)
  if (any(after!=0 & abs(after-before)>1e-6*pmax(abs(before), .Machine$double.eps))) {
    stop("Masked wide weights must be either zero or unchanged")
  }
  transfer <- unname(as.matrix(helpRfuncs::read.file(diagnostic_option(args, "transfer"))))
  if (!is.numeric(transfer) || !length(transfer) || any(!is.finite(transfer) | transfer<0)) {
    stop("Transfer matrix must contain finite, non-negative counts")
  }
  spec_ids <- diagnostic_numeric(spec, "groupID")
  wide_ids <- diagnostic_numeric(wide, "groupID")
  if (!all(diagnostic_ids(spec_ids, nrow(transfer), "spec groupID")) ||
      !all(diagnostic_ids(wide_ids, ncol(transfer), "wide groupID"))) {
    stop("Calibration group IDs must be assigned transfer-matrix indices")
  }
  represented <- tabulate(spec_ids[old>0], nbins=nrow(transfer))>0
  supported <- colSums(transfer[represented,,drop=FALSE])>0
  if (any(after[!supported[wide_ids]]!=0)) stop("Unsupported wide cells still have non-zero weights")
  retained <- supported[wide_ids]
  if (any(abs(after[retained]-before[retained])>1e-6*pmax(abs(before[retained]), .Machine$double.eps))) {
    stop("Supported wide-cell weights were not retained")
  }
  diagnostic_hist(log10(factor[factor>0]),
                  sprintf("SOMweight factors: %s / %s positive", sum(factor>0), length(factor)),
                  "log10(SOMweight)")
  diagnostic_nz(diagnostic_numeric(spec, z), old, w)
  groups <- diagnostic_numeric(wide, "groupID")
  valid <- diagnostic_ids(groups, max(groups[is.finite(groups)], 1), "wide groupID")
  before_groups <- if (any(valid)) rowsum(before[valid], groups[valid], reorder=TRUE) else matrix(numeric(),0,1)
  after_groups <- if (any(valid)) rowsum(after[valid], groups[valid], reorder=TRUE) else matrix(numeric(),0,1)
  if (nrow(before_groups)) {
    diagnostic_integer_plot(as.numeric(rownames(before_groups)), before_groups[,1], "Wide weight retention",
                            "Wide group ID (non-spatial)", "Total weight", type="l",
                            ylim=c(0,max(before_groups)*1.05+.Machine$double.eps))
    lines(as.numeric(rownames(after_groups)), after_groups[,1], col="#B2182B", lwd=2)
    legend("topright", c("Before", "Gold"), col=c("black", "#B2182B"), lty=1, bty="n")
  } else diagnostic_empty("Wide weight retention", "No assigned wide groups")
  diagnostic_bars(c(sum(before>0 & after>0), sum(before>0 & after==0), sum(before==0)),
                  c("Retained positive", "Newly zeroed", "Already zero"), "Wide source weight status", "Sources")
  scaled <- if (any(w>0)) w/max(w) else w
  effective <- if (sum(scaled^2)>0) sum(scaled)^2/sum(scaled^2) else 0
  mtext(sprintf("Spec n(z) uses SOMweight x original weight; ESS %.1f; wide total %.6g -> %.6g",
                effective, sum(before), sum(after)), side=1, outer=TRUE, line=0.2, cex=0.75)
  invisible(list(effective=effective, supported=supported, calibrated=w))
}

plot_diagnostic_nz_priors <- function(args) {
  bias <- as.numeric(scan(args$input, quiet=TRUE))
  covariance <- unname(as.matrix(read.table(diagnostic_option(args, "covariance"), header=FALSE)))
  uncorrelated <- as.numeric(scan(diagnostic_option(args, "uncorrelated"), quiet=TRUE))
  n <- length(bias)
  if (!n || !is.numeric(covariance) || any(!is.finite(c(bias, covariance, uncorrelated))) ||
      !identical(dim(covariance), c(n,n)) || length(uncorrelated)!=n ||
      !isSymmetric(covariance, tol=1e-10) || any(diag(covariance)<0)) stop("Invalid n(z) prior dimensions or covariance")
  scale <- max(abs(covariance))
  if (any(eigen(covariance, symmetric=TRUE, only.values=TRUE)$values < -1e-10*scale)) {
    stop("n(z) prior covariance is not positive semidefinite")
  }
  error <- sqrt(diag(covariance))
  if (any(covariance[error==0,,drop=FALSE]!=0)) stop("Zero-variance prior rows must have zero covariance")
  diagnostic_integer_plot(seq_len(n), bias, "Input n(z) priors (1 sigma)",
                          "Tomographic bin", "Mean-redshift bias", pch=16,
                          xlim=c(.5,n+.5), ylim=range(0,bias-error,bias+error)+c(-1,1)*max(error,.01)*.1)
  if (any(error>0)) magicaxis::magerr(seq_len(n)[error>0], bias[error>0], ylo=error[error>0])
  abline(h=0, col="grey60", lty=2)
  diagnostic_integer_plot(seq_len(n), uncorrelated, "Decorrelated prior means",
                          "Whitened parameter index", "Decorrelated mean (unit-sigma prior)",
                          pch=16, xlim=c(.5,n+.5), ylim=range(0,uncorrelated))
  abline(h=0, col="grey60", lty=2)
  palette <- colorRampPalette(c("#2166AC", "white", "#B2182B"))(101)
  magicaxis::magimage(seq_len(n), seq_len(n), covariance, magmap=FALSE, col=palette,
                     zlim=c(-1,1)*if (scale>0) scale else 1, axes=FALSE,
                     xlim=c(.5,n+.5), ylim=c(n+.5,.5), xlab="Bin", ylab="Bin")
  axis(1, at=seq_len(n), labels=seq_len(n))
  axis(2, at=seq_len(n), labels=seq_len(n))
  box()
  title(main=paste("Prior covariance; max |C| =", format(scale, digits=3)))
  correlation <- matrix(NA_real_, n, n)
  active <- error>0
  if (any(active)) correlation[active,active] <- cov2cor(covariance[active,active,drop=FALSE])
  helpRfuncs::plot_covcor(correlation, type="cor", text=FALSE, col=palette, zlim=c(-1,1),
                         axes=FALSE, xlab="Bin", ylab="Bin")
  axis(1, at=seq_len(n), labels=seq_len(n))
  axis(2, at=seq_len(n), labels=seq_len(n))
  box()
  title(main="Prior correlation (-1 blue; +1 red)")
  missing <- which(is.na(correlation), arr.ind=TRUE)
  if (nrow(missing)) rect(missing[,1]-.5, missing[,2]-.5, missing[,1]+.5, missing[,2]+.5,
                         col="grey85", border=NA)
}

run_nz_diagnostic <- function(args) {
  kind <- diagnostic_option(args, "kind")
  plotter <- switch(kind, som_training=plot_diagnostic_som_training,
                    som_assignment=plot_diagnostic_som_assignment, noise=plot_diagnostic_noise,
                    spatial=plot_diagnostic_spatial, label_match=plot_diagnostic_label_match,
                    simulation_match=plot_diagnostic_simulation_match,
                    prior_weights=plot_diagnostic_prior_weights, som_weights=plot_diagnostic_som_weights,
                    nz_priors=plot_diagnostic_nz_priors, stop(paste("Unknown diagnostic kind:", kind)))
  input <- diagnostic_option(args, "input")
  output <- diagnostic_option(args, "output")
  if (!file.exists(input)) stop(paste("Missing input:", input))
  heading <- diagnostic_option(args, "title", FALSE)
  if (is.null(heading)) heading <- kind
  pdf(output, width=13, height=10, title=paste(heading, basename(input)), onefile=TRUE)
  on.exit(dev.off())
  par(mfrow=c(2,2), mar=c(6,5,3.5,1), oma=c(2,0,3,0), cex=0.85)
  previous_hook <- getHook("plot.new")
  setHook("plot.new", function() {
    mtext(paste(heading, "-", basename(input)), side=3, outer=TRUE, line=1, cex=1)
  }, action="append")
  on.exit(setHook("plot.new", previous_hook, action="replace"), add=TRUE)
  result <- plotter(args)
  invisible(result)
}

if (sys.nframe()==0L) {
  parser <- arg_parser("Science-processing diagnostics for the Nz demo; inputs are unchanged.")
  for (name in c("kind", "input", "output", "title", "reference", "som", "wide", "transfer",
                 "covariance", "uncorrelated", "label", "original_weight", "weight",
                 "z", "sim_z", "ra", "dec", "mag")) {
    parser <- add_argument(parser, paste0("--", name), type="character", help=paste(name, "input"))
  }
  for (name in c("features", "data_features", "sim_features", "infilt", "outfilt", "stdev", "sys_stdev")) {
    parser <- add_argument(parser, paste0("--", name), nargs=Inf, type="character", help=paste(name, "list"))
  }
  run_nz_diagnostic(parse_args(parser))
}
