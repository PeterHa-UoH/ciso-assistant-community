# libtool-ltdl Missing Library Fix

## Error
```
/usr/bin/ld: cannot find -lltdl: No such file or directory
collect2: error: ld returned 1 exit status
error: command '/usr/bin/gcc' failed with exit code 1
ERROR: Failed building wheel for xmlsec
```

## Root Cause
The xmlsec Python package requires the `libtool-ltdl` library (`-lltdl`) during compilation, but the development headers and library were not installed.

## Fix Applied
Added `libtool-ltdl-devel` to system dependencies:

```bash
yum install -y \
    # ... other packages
    libtool-ltdl-devel \   # NEW: Provides libtool dynamic loader library
    pkg-config
```

## Why This Package Is Needed
- `xmlsec` uses `libtool`'s dynamic loader (`libltdl`) for plugin loading
- The error `-lltdl` means the linker is looking for `libltdl.so`
- `libtool-ltdl-devel` provides:
  - `/usr/lib64/libltdl.so` (shared library)
  - `/usr/include/ltdl.h` (header files)

## Deployment
Upload the updated script and re-run:
```bash
sudo ~/03-backend-deploy.sh
```

The xmlsec compilation should now succeed.
