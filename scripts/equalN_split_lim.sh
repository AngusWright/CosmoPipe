#=========================================
#
# File Name : equalN_split.sh
# Created By : awright
# Creation Date : 04-07-2023
# Last Modified : Thu Nov 26 08:43:02 2026
#
#=========================================

#Define the output filename 
input="@DB:DATAHEAD@"
output=${input}
outext=${output##*.}
outbase=${output//.${outext}/}
#Construct the list of output names 
outlist=''
outlist_trunc=''

##Split catalogues in the DATAHEAD into NSPLIT regions 
#@P_RSCRIPT@ @RUNROOT@/@SCRIPTPATH@/equalN_split.R \
#  -i @DB:DATAHEAD@ \
#  -n @BV:NSPLIT@ \
#  -v @BV:SPLITVAR@ \
#  -o ${outlist} 2>&1

#Split catalogues in the DATAHEAD into NSPLIT regions
splitfile=${output//.${outext}/_splits.${outext}}
#Step 1, define the splits 
@P_RSCRIPT@ @RUNROOT@/@SCRIPTPATH@/equalN_split.R \
  -i @DB:DATAHEAD@ \
  -n @BV:NSPLIT@ \
  -v @BV:SPLITVAR@ \
  --limits.only \
  -o ${splitfile} 2>&1 

limits=`tail -1 ${splitfile}`
if [ "${limits}" == '' ]
then 
  _message "@RED@ERROR@BLU@ - No limits produced?!@DEF@\n"
  exit 1 
fi 

#cut on the split variable column 
for i in `seq @BV:NSPLIT@ `
do 
  #Define the limits from the limits variable {{{
  TV_lo=`echo $limits | awk -v n=$i '{print $n}'`
  TV_hi=`echo $limits | awk -v n=$i '{print $(n+1)}'`
  #}}}
  outname=${outbase}_${i}.${outext}
  #Construct the output tomographic bin {{{
  _message "   > @BLU@Constructing catalogue for split bin ${i}@DEF@ ($TV_lo < @BV:SPLITVAR@ <= $TV_hi)"
  #Select sources using required filter condition 
  @RUNROOT@/INSTALL/theli-1.6.1/bin/@MACHINE@/ldacfilter \
    -i @DB:DATAHEAD@ \
  	-o ${outname} \
  	-t OBJECTS \
    -c "((@BV:SPLITVAR@>${TV_lo})AND(@BV:SPLITVAR@<=${TV_hi}));" 2>&1
  #}}}

  outlist="${outlist} ${outname}"
  outlist_trunc="${outlist_trunc} ${outbase##*/}_${i}.${outext}"
done 

#Update the datahead 
_replace_datahead "${input}" "${outlist_trunc}"

