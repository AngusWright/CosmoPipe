#=========================================
#
# File Name : discard.sh
# Created By : awright
# Creation Date : 25-04-2023
# Last Modified : Thu Nov 26 08:55:27 2026
#
#=========================================

#Number of files in the datahead 
allfiles="@DB:ALLHEAD@"
NHEAD=`echo ${allfiles} | awk '{print NF}'`

#Number of files to keep 
NKEEP=@BV:NKEEP@

#Generate the indices 
mapfile -t IKEEP < <(shuf -i 1-${NHEAD} -n ${NKEEP} | sort -n)
IKEEP=${IKEEP[@]}

count=0
#Loop through datahead 
for file in ${allfiles}
do 
  #This is the count-th file 
  count=$((count+1))
  #Loop through indices to keep 
  keep=False
  for j in ${IKEEP}
  do 
    #Is the count-th file one to keep?
    if [ $j == $count ] 
    then 
      keep=True
      break
    fi 
  done 
  if [ "${keep}" == "False" ]
  then 
    _replace_datahead "${file}" ""
  fi 
done 


