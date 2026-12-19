import os

cpp = os.path.expanduser("~/pins-t630-create/src/pins-src/artifacts/src/indi/drivers/ccd/ccd_simulator.cpp")
t = open(cpp).read()

# 1. Default-Pfad, Enabled-Status & SV605CC-Maße
t = t.replace('DirectoryTP[0].fill("LOCATION", "Location", getenv("HOME"));',
              'DirectoryTP[0].fill("LOCATION", "Location", (std::string(getenv("HOME")) + "/pins-t630-runtime/test-fits").c_str());')
t = t.replace('DirectorySP[INDI_ENABLED].fill("INDI_ENABLED", "Enabled", ISS_OFF);',
              'DirectorySP[INDI_ENABLED].fill("INDI_ENABLED", "Enabled", ISS_ON);')
t = t.replace('DirectorySP[INDI_DISABLED].fill("INDI_DISABLED", "Disabled", ISS_ON);',
              'DirectorySP[INDI_DISABLED].fill("INDI_DISABLED", "Disabled", ISS_OFF);')
t = t.replace('"CCD X resolution", "%4.0f", 512, 8192, 512, 1280', '"CCD X resolution", "%4.0f", 512, 8192, 512, 3008')
t = t.replace('"CCD Y resolution", "%4.0f", 512, 8192, 512, 1024', '"CCD Y resolution", "%4.0f", 512, 8192, 512, 3008')
t = t.replace('"CCD X Pixel Size", "%4.2f", 1, 30, 5, 5.2', '"CCD X Pixel Size", "%4.2f", 1, 30, 5, 3.76')
t = t.replace('"CCD Y Pixel Size", "%4.2f", 1, 30, 5, 5.2', '"CCD Y Pixel Size", "%4.2f", 1, 30, 5, 3.76')

# 2. Verzeichnis beim Start direkt einlesen (nach DirectorySP.fill)
target_dir_fill = 'DirectorySP.fill(getDeviceName(), "CCD_DIRECTORY_TOGGLE", "Use Dir.", SIMULATOR_TAB, IP_RW, ISR_1OFMANY, 60, IPS_IDLE);'
if "watchDirectory();" not in t.split(target_dir_fill)[1][:150]:
    t = t.replace(target_dir_fill,
                  target_dir_fill + '\n    if (DirectorySP[INDI_ENABLED].getState() == ISS_ON)\n        watchDirectory();', 1)

# 3. Fehlende PIXSIZE1 abfangen (cfitsio status zurücksetzen)
if "pixel_size = 3.76;" not in t:
    t = t.replace('if (fits_read_key_dbl(fptr, "PIXSIZE1", &pixel_size, comment, &status))\n    {',
                  'if (fits_read_key_dbl(fptr, "PIXSIZE1", &pixel_size, comment, &status))\n    {\n        status = 0;\n        pixel_size = 3.76;\n    }\n    if (false)\n    {', 1)

# 4. Fehlendes BAYERPAT abfangen (cfitsio status zurücksetzen, sonst scheitert fits_read_img!)
old_bayer = 'if (fits_read_key_str(fptr, "BAYERPAT", bayer_pattern, comment, &status))\n    {'
new_bayer = 'if (fits_read_key_str(fptr, "BAYERPAT", bayer_pattern, comment, &status))\n    {\n        status = 0;\n        bayer_pattern[0] = \'\\0\';'
if "bayer_pattern[0] = '\\0';" not in t:
    t = t.replace(old_bayer, new_bayer, 1)

open(cpp, "w").write(t)
print("ccd_simulator.cpp erfolgreich gepatcht")
