#=========================================
#
# File Name : spatial_split.R
# Created By : awright
# Creation Date : 10-07-2023
# Last Modified : Wed Jul  8 13:21:21 2026
#
#=========================================

#Split a catalogue into N spatial regions, with 
#optimal size/separation given an input aspect ratio

#Read input parameters 
inputs<-commandArgs(TRUE) 
 #Interpret the command line options {{{
bins_only<-FALSE
sphere<-FALSE
badval<- -999
while (length(inputs)!=0) {
  #Check for valid specification {{{
  while (length(inputs)!=0 && inputs[1]=='') { inputs<-inputs[-1] }  
  if (!grepl('^-',inputs[1])) {
    print(inputs)
    stop(paste("Incorrect options provided!"))
  }
  #/*fend*/}}}
  if (inputs[1]=='-i') { 
    #Read the input catalogue /*fold*/ {{{
    inputs<-inputs[-1]
    input.cat<-inputs[1]
    inputs<-inputs[-1]
    #/*fold*/}}}
  } else if (inputs[1]=='-o') { 
    #Read the output catalogue(s) /*fold*/ {{{
    inputs<-inputs[-1]
    if (any(grepl('^-',inputs))) { 
      output.cats<-inputs[1:(which(grepl('^-',inputs))[1]-1)]
      inputs<-inputs[-(1:(which(grepl('^-',inputs))[1]-1))]
    } else { 
      output.cats<-inputs
      inputs<-NULL
    } 
    #/*fold*/}}}
  } else if (inputs[1]=='-n') { 
    #Read the number of splits /*fold*/ {{{
    inputs<-inputs[-1]
    nsplit<-as.integer(inputs[1])
    if (!is.finite(nsplit) || nsplit<1 || nsplit!=as.numeric(inputs[1])) {
      stop(paste("Provided number of splits is not a positive finite integer:",inputs[1]))
    }
    inputs<-inputs[-1]
    #/*fold*/}}}
  } else if (inputs[1]=='-k') { 
    #Read the number of splits /*fold*/ {{{
    inputs<-inputs[-1]
    nsplitkeep<-as.integer(inputs[1])
    if (!is.finite(nsplitkeep) || nsplitkeep<1 || nsplitkeep!=as.numeric(inputs[1])) {
      stop(paste("Provided number of splits-to-keep is not a positive finite integer:",inputs[1]))
    }
    inputs<-inputs[-1]
    #/*fold*/}}}
  } else if (inputs[1]=='-a') { 
    #Read the target aspect-ratio /*fold*/ {{{
    inputs<-inputs[-1]
    asp<-as.numeric(inputs[1])
    if (!is.finite(asp)) { 
      stop(paste("Provided target aspect-ratio is not finite:",inputs[1]))
    }
    if (asp<=0) {
      stop(paste("Provided target aspect-ratio is not positive:",inputs[1]))
    }
    inputs<-inputs[-1]
    #/*fold*/}}}
  } else if (inputs[1]=='-v') { 
    #Read the spatial column names /*fold*/ {{{
    inputs<-inputs[-1]
    x.name<-inputs[1]
    y.name<-inputs[2]
    inputs<-inputs[-2:-1]
    #/*fold*/}}}
  } else if (inputs[1]=='--binsonly') { 
    #output bin index rather than catalogues /*fold*/ {{{
    inputs<-inputs[-1]
    bins_only<-TRUE
    #/*fold*/}}}
  } else if (inputs[1]=='--sphere') { 
    #Read the spatial column names /*fold*/ {{{
    inputs<-inputs[-1]
    sphere<-TRUE
    #/*fold*/}}}
  } else {
    stop(paste("Unknown option",inputs[1]))
  }
}
#}}}

if (!exists("nsplitkeep")) { 
  nsplitkeep<-nsplit
}
if (nsplitkeep>nsplit) stop("nsplitkeep cannot exceed nsplit")

#Check that length of the output files is correct {{{
if (!bins_only) { 
  if (length(output.cats)!=nsplitkeep) { 
    stop("Output file list must be of length nsplitkeep") 
  }
} else if (length(output.cats)!=1L) {
  stop("--binsonly requires exactly one output file")
}
#}}}

#Read the input catalogue {{{
if (grepl("\\.(fits|cat)$",input.cat,ignore.case=TRUE)) {
  columns<-helpRfuncs::read.colnames(input.cat)
} else {
  columns<-colnames(helpRfuncs::read.file(input.cat,nrow=100))
}
#}}}

#Check that the x.name and y.name varaibles are in the catalogue 
if ((!x.name %in% columns) & (!y.name %in% columns)) {
  stop(paste("Neither",x.name,"nor",y.name,"variables are in the provided catalogue!")) 
} else if (!x.name %in% columns) {
  stop(paste(x.name,"variable is not in provided catalogue!")) 
} else if (!y.name %in% columns) {
  stop(paste(y.name,"variable is not in provided catalogue!")) 
}

#Read the input catalogue {{{
cat<-helpRfuncs::read.file(input.cat,cols=c(x.name,y.name))
#}}}

#Set up the cut object (for faster splitting) {{{
tmp<-data.frame(x=cat[[x.name]],y=cat[[y.name]])
if (nrow(tmp)==0L || !is.numeric(tmp$x) || !is.numeric(tmp$y) ||
    any(!is.finite(tmp$x)) || any(!is.finite(tmp$y))) {
  stop("Spatial coordinates must be non-empty, finite numeric columns")
}
#}}}

#X range and Y range {{{
if (any(tmp$x==badval)) { 
  cat("WARNING: Catalogue has x-values which are bad!\n")
  x.range<-range(tmp$x[which(tmp$x!=badval)],na.rm=T)
} else { 
  x.range<-range(tmp$x,na.rm=T)
} 
if (any(tmp$y==badval)) { 
  cat("WARNING: Catalogue has y-values which are bad!\n")
  y.range<-range(tmp$y[which(tmp$y!=badval)],na.rm=T)
} else { 
  y.range<-range(tmp$y,na.rm=T)
} 
#}}}

cat(paste0("x.range: ",'[',x.range[1],',',x.range[2],']\n'))
cat(paste0("y.range: ",'[',y.range[1],',',y.range[2],']\n'))

#Do sphere correction? {{{
if (sphere) { 
  cat(paste("correcting for spherical projection\n"))
  x.median<-median(tmp$x)
  tmp$x<-(tmp$x-x.median)*cos(tmp$y*pi/180)+x.median
}
#}}}

#Define the aspect ratio of the input data {{{
data_asp=diff(range(tmp$y))/diff(range(tmp$x))
if (!is.finite(data_asp) || data_asp<=0) {
  stop("Spatial coordinates must span non-zero ranges in both dimensions")
}
cat(paste("data aspect ratio:",data_asp,"\n"))
#}}}
#Define the initial nsplit using requested aspect ratio {{{
nsplit.x<-max(c(round(sqrt(nsplit/data_asp/asp)),1))
nsplit.y<-nsplit/nsplit.x
#}}}

cat(paste("starting nsplit.x:",nsplit.x,"\nstarting nsplit.y:",nsplit.y,"\n"))

count=0
while (nsplit.x%%1>0 | nsplit.y%%1>0) {
  #Check for infinite loop {{{
  if (count>1e6) {
    stop("Unable to construct an nsplit binning by adapting aspect ratio")
  }
  #}}}
  #Update the aspect ratio {{{
  if (asp>1) {
    asp=asp*1.05
  } else if (asp==1) {
    asp=1.05
  } else {
    asp=asp/1.05
  }
  #}}}
  #Update x splits {{{
  nsplit.x<-max(c(round(sqrt(nsplit/data_asp/asp)),1))
  #}}}
  #Construct y splits {{{
  nsplit.y<-nsplit/nsplit.x
  #}}}
  #Update count {{{
  count<-count+1
  #}}}
}

cat(paste("final nsplit.x:",nsplit.x,'\nfinal nsplit.y:',nsplit.y,'\n'))

#Create bins, and deal with particularly narrow input data {{{
if (nsplit.x==1 & nsplit.y>1) {
  #Bin only in y {{{
  if (any(tmp$y==badval)) { 
    cat('binning only in y (with good values only)!\nEntries with bad y values are randomly assigned to a bin!')
    bins<-rep(NA,nrow(tmp)) 
    good.y<-tmp$y!=badval
    bins[good.y]<-cut(tmp$y[good.y],breaks=nsplit.y,include.lowest=TRUE,labels=FALSE)
    bins[!good.y]<-sample(1:nsplit.y,size=length(which(!good.y)),replace=T)
  } else { 
    cat('binning only in y!\n')
    bins<-cut(tmp$y,breaks=nsplit.y,include.lowest=TRUE,labels=FALSE)
  } 
  #}}}
} else if (nsplit.y==1 & nsplit.x>1) {
  #Bin only in x {{{
  if (any(tmp$x==badval)) { 
    cat('binning only in x (with good values only)!\nEntries with bad x values are randomly assigned to a bin!')
    bins<-rep(NA,nrow(tmp)) 
    good.x<-tmp$x!=badval
    bins[good.x]<-cut(tmp$x[good.x],breaks=nsplit.x,include.lowest=TRUE,labels=FALSE)
    bins[!good.x]<-sample(1:nsplit.x,size=length(which(!good.x)),replace=T)
  } else { 
    cat('binning only in x!\n')
    bins<-cut(tmp$x,breaks=nsplit.x,include.lowest=TRUE,labels=FALSE)
  } 
  #}}}
} else if (nsplit.x==1 & nsplit.y==1) {
  #There is only one bin?! {{{
  cat('Only one bin!\n')
  bins<-rep(1,nrow(tmp))
  #}}}
} else {
  #Bin in x & y {{{
  if (any(tmp$x==badval)|any(tmp$y==badval)) { 
    cat('binning in x & y (with good values only)!\nEntries with bad x or y values are randomly assigned to a bin!')
    bins<-rep(NA,nrow(tmp)) 
    good.x<-tmp$x!=badval
    good.y<-tmp$y!=badval
    good<-good.x & good.y 
    x.bin<-cut(tmp$x[good],breaks=nsplit.x,include.lowest=TRUE,labels=FALSE)
    y.bin<-cut(tmp$y[good],breaks=nsplit.y,include.lowest=TRUE,labels=FALSE)
    bins[good]<-x.bin+as.integer(nsplit.x)*(y.bin-1L)
    bins[!good]<-sample(1:nsplit,size=length(which(!good)),replace=T)
  } else { 
    cat('binning in x & y\n')
    x.bin<-cut(tmp$x,breaks=nsplit.x,include.lowest=TRUE,labels=FALSE)
    y.bin<-cut(tmp$y,breaks=nsplit.y,include.lowest=TRUE,labels=FALSE)
    bins<-x.bin+as.integer(nsplit.x)*(y.bin-1L)
  } 
  #}}}
}
#}}}

cat('bin occupation:\n')
occupation<-tabulate(bins,nbins=nsplit)
print(as.table(setNames(occupation,seq_len(nsplit))))

#Output the effective aspect ratio and number of bins {{{
cat(paste0("asp=",nsplit.y/nsplit.x/data_asp," n=",nsplit.y*nsplit.x,'\n'))
#}}}

eligible<-occupation>0
if (nsplitkeep!=nsplit) {
  typical<-median(occupation[eligible])
  minimum<-0.5*typical
  sparse<-which(eligible & occupation<minimum)
  if (length(sparse)) {
    cat(paste0("Excluding low-occupation splits: ",paste(sparse,collapse=", "),
               " (fewer than ",minimum," sources; half the non-empty median ",typical,")\n"))
  }
  eligible<-eligible & occupation>=minimum
  if (sum(eligible)<nsplitkeep) {
    stop(paste("Only",sum(eligible),"splits meet the minimum occupation of",minimum,
               "sources, but nsplitkeep is",nsplitkeep))
  }
}

#For each split, output the catalogue {{{
if (bins_only) { 
  if (nsplit!=nsplitkeep) { 
    split_order<-sample(seq_len(nsplit))
    selected<-head(split_order[eligible[split_order]],nsplitkeep)
    bin_map<-numeric(nsplit)
    bin_map[selected]<-seq_along(selected)
    bins<-bin_map[bins]
  }
  cat(paste("Outputting single file with bin ids!\n"))
  cat$spatial_bins<-bins
  helpRfuncs::write.file(file=output.cats[1],cat)
} else { 
  nwritten<-0
  rows_by_bin<-split(seq_along(bins),bins)
  for (i in sample(seq_len(nsplit))) { #Sample randomises the order
    if (!eligible[i]) {
      if (occupation[i]==0) cat(paste("WARNING: split",i,"contains no sources?!\n"))
      next
    }
    #Select the relevant sources {{{
    out<-cat[rows_by_bin[[as.character(i)]],]
    #}}}
    if (nrow(out)==0) { 
      cat(paste("WARNING: split",i,"contains no sources?!\n"))
    } else { 
      nwritten<-nwritten+1
      #Write the file {{{
      helpRfuncs::write.file(file=output.cats[nwritten],out)
      #}}}
    }
    if (nwritten==nsplitkeep) { 
      break
    }
  } 
  if (nwritten==0) { 
    stop("Nothing was written to disk?!") 
  }
}
#}}}

#Finish
