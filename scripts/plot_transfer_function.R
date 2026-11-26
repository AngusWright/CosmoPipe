library(argparser)
library(kohonen)

parser<-arg_parser("Plot deep and wide coverage of a paired-source transfer matrix.")
parser<-add_argument(parser,"--input",short="-i",help="transfer matrix from compute_transfer_function")
parser<-add_argument(parser,"--output",short="-o",help="output summary PDF")
parser<-add_argument(parser,"--deep_dim",nargs=Inf,type="character",
                     help="deep SOM dimensions, in x-y order (default: 75 150)")
parser<-add_argument(parser,"--wide_dim",nargs=Inf,type="character",
                     help="wide SOM dimensions, in x-y order (default: 21 21)")
parser<-add_argument(parser,"--ncluster",type="numeric",default=Inf,
                     help="NCLUSTER used to compute the transfer matrix")
args<-parse_args(parser)
dimension_defaults<-list(deep_dim=c(75,150),wide_dim=c(21,21))
for (name in names(dimension_defaults)) {
  values<-args[[name]]
  # Omitted character options are NA; an explicit "NA" remains invalid input.
  args[[name]]<-if (length(values)==1L && is.na(values)) dimension_defaults[[name]] else
    as.numeric(helpRfuncs::vecsplit(values," "))
}

for (name in c("input","output")) {
  if (is.na(args[[name]]) || !nzchar(args[[name]])) {
    stop(paste0("--",name," is required"))
  }
}
for (dimension in list(args$deep_dim,args$wide_dim)) {
  if (length(dimension)!=2L || any(!is.finite(dimension) | dimension<1 |
                                  dimension!=floor(dimension)) ||
      prod(dimension)>.Machine$integer.max) {
    stop("SOM dimensions must contain two finite positive integers with a supported grid size")
  }
}
if (length(args$ncluster)!=1L || is.na(args$ncluster) || args$ncluster<1 ||
    (is.finite(args$ncluster) && args$ncluster!=floor(args$ncluster))) {
  stop("--ncluster must be a positive integer or Inf")
}
transfer<-unname(as.matrix(helpRfuncs::read.file(args$input)))
if (!is.numeric(transfer) || any(!is.finite(transfer) | transfer<0 |
                                transfer!=floor(transfer))) {
  stop("The transfer matrix must contain finite non-negative integer source counts")
}
expected<-c(min(prod(args$deep_dim),args$ncluster),
            min(prod(args$wide_dim),args$ncluster))
if (!identical(dim(transfer),as.integer(expected))) {
  stop("Transfer dimensions disagree with DEEPSOM_DIM, WIDESOM_DIM and NCLUSTER (deep rows, wide columns)")
}
deep_counts<-rowSums(transfer)
wide_counts<-colSums(transfer)
deep_links<-rowSums(transfer>0)
wide_links<-colSums(transfer>0)
total<-sum(transfer)
if (!is.finite(total)) stop("Paired-source counts overflowed")
if (total==0) warning("The transfer matrix contains no paired sources")

clustered<-is.finite(args$ncluster)
count_limit<-max(1,log10(1+max(deep_counts,wide_counts)))
link_limit<-max(1,log10(1+max(deep_links,wide_links)))
count_palette<-colorRampPalette(c("#DBEAFE","#2563EB","#172554"))
link_palette<-colorRampPalette(c("#EDE9FE","#7C3AED","#3B0764"))
empty_colour<-"#D1D5DB"
format_count<-function(value) format(value,big.mark=",",scientific=FALSE,trim=TRUE)

plot_coverage<-function(values,dimension,sample,quantity,palette,limit) {
  supported<-sum(values>0)
  unit<-if (clustered) "groups" else "units"
  heading<-paste0(sample,": ",quantity,"\n",format_count(supported)," / ",
                  format_count(length(values))," supported ",unit,
                  sprintf(" (%.1f%%)",100*supported/length(values)))
  property<-log10(1+values)
  colours<-palette(100)[pmax(1L,pmin(100L,1L+floor(99*property/limit)))]
  colours[values==0]<-empty_colour
  if (clustered) {
    par(mar=c(4,5,3,0.8))
    ids<-seq_along(values)
    plot(ids,property,type="n",axes=FALSE,xlim=c(0.5,length(values)+0.5),
         ylim=c(0,limit+0.01),xlab=paste(sample,"group ID"),
         ylab="log10(1 + N)",main=heading,cex.main=0.95)
    ticks<-if (length(ids)<=10) ids else pretty(range(ids))
    ticks<-ticks[ticks>=1 & ticks<=length(ids) & ticks==floor(ticks)]
    axis(1,at=ticks)
    magicaxis::magaxis(side=2)
    segments(ids,0,ids,property,col=colours)
    points(ids[values==0],rep(0,sum(values==0)),pch=15,cex=0.45,col=empty_colour)
    box()
  } else {
    # Only unit ordering is reconstructed; no trained codebook or topology is inferred.
    som<-structure(list(grid=kohonen::somgrid(dimension[1],dimension[2],topo="rectangular"),
                        codes=list(coverage=matrix(property,ncol=1))),
                   class="kohonen")
    # Explicit colours keep both SOMs on the same scale, even for constant coverage.
    # Reserve a title margin without drawing the heading over tall unit grids.
    plot(som,type="mapping",classif=integer(),pchs=NA,bgcol=colours,
         main=" ",heatkey=FALSE,shape="straight",border=NA,
         keepMargins=TRUE,cex.main=0.95)
    title(main=heading,line=1,cex.main=0.95)
  }
}

plot_key<-function(palette,limit,label) {
  par(mar=c(3,0.5,3,3.3),las=1)
  gradient<-seq(0,limit,length.out=100)
  image(c(0,1),gradient,matrix(rep(gradient,each=2),nrow=2),
        col=palette(100),zlim=c(0,limit),axes=FALSE,xlab="",ylab="",useRaster=TRUE)
  magicaxis::magaxis(side=4)
  box()
  mtext("log10(1 + N)",side=3,line=0.6,cex=0.7)
  mtext(label,side=1,line=1.1,cex=0.7)
}

directory<-dirname(args$output)
if (!dir.exists(directory) && !dir.create(directory,recursive=TRUE)) {
  stop(paste("Cannot create output directory",directory))
}
plot_summary<-function() {
  pdf(args$output,width=12,height=9,title=paste("Transfer coverage:",basename(args$input)))
  on.exit(dev.off())
  par(oma=c(3,0,4,0),cex=0.85)
  if (clustered) par(mfrow=c(2,2)) else
    layout(matrix(1:6,nrow=2,byrow=TRUE),widths=c(1,1,0.23))
  plot_coverage(deep_counts,args$deep_dim,"Deep","paired sources",count_palette,count_limit)
  plot_coverage(wide_counts,args$wide_dim,"Wide","paired sources",count_palette,count_limit)
  if (!clustered) plot_key(count_palette,count_limit,"Paired sources")
  plot_coverage(deep_links,args$deep_dim,"Deep",
                paste("linked wide",if (clustered) "groups" else "cells"),link_palette,link_limit)
  plot_coverage(wide_links,args$wide_dim,"Wide",
                paste("linked deep",if (clustered) "groups" else "cells"),link_palette,link_limit)
  if (!clustered) plot_key(link_palette,link_limit,"Linked cells")
  mtext(paste("Transfer-function coverage:",basename(args$input)),
        side=3,outer=TRUE,line=1.7,cex=1.3,font=2)
  mtext(paste(format_count(total),"paired sources;",format_count(sum(transfer>0)),
              "occupied deep-wide links"),side=3,outer=TRUE,line=0.4,cex=0.95)
  mtext("Coverage refers to the paired sample only. Grey: no transfer support.",
        side=1,outer=TRUE,line=0.5,cex=0.85)
  mtext(if (clustered) "Finite NCLUSTER: group IDs are non-spatial; no SOM unit map is inferred."
        else "Rectangular unit-ID grids from configured dimensions; x varies fastest.",
        side=1,outer=TRUE,line=1.6,cex=0.8,col="grey35")
}
plot_summary()
cat("Wrote transfer coverage to",args$output,"\n")
