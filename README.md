## Loading the kernel
### Finding the root_dir entry for kernel file
1. need to calculate the LBA of the kernel
2. find and load root_dir
    - for this we need LBA of root_dir and its size in sectors
    - total no of entries is [bdb_dir_entry_counts]
    - size of each entry is 32Bytes
    - and [bdb_bytes_per_sector] bytes makes one sector
    - so total no. of sectors to load, in order to get the whole root_dir is 
    ```
    total size in sectors = ceil((32 * [bdb_dir_entry_counts])/[bdb_bytes_per_sector])
    ```
    - in order to do ceil(), we simply check remainder after the last division, and INC if NZ
3. after loading root_dir, we need to find the entry corresponding to out kernel filename
4. once found the entry, we look at the bytes 26-27 for starting cluster number and the next 4 bytes for file size

### loading the kernel sectors
In order to load the kernel bytes, we need to refer to the FAT. In the FAT file, entries corresponding to the cluster number refer to the next cluster, and we continue this to find the next cluster iteratively, until we find a specific set of bytes greater than 0xFF8, which marks the end of the file.
1. we loop following the above strategy, and keep loading the cluster data one by one until we hit the EOF mark.
2. once we get the next cluster, we need to adjust for FAT12's 12 bit system. In FAT12, each entry in FAT is 12 Bytes, so each even cluster uses the lower 12bits and the odd clusters use the upper 12bits

### Executing kernel code
Once the kernel is loaded, in order to execute it, just make a long jump to the loaded address, i.e., `kernel_load_segment:offset`
