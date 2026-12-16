#!/usr/bin/env bash
set -e
BUILD_LOG="$HOME/update-tns-build-$(date +%Y%m%d-%H%M%S).log"
exec > >(tee -a "$BUILD_LOG") 2>&1

WORK_DIR="$HOME/tns-build-src"
STAGE_DIR="/tmp/tns-update-pkg"
OUT_FILE="$HOME/tns-update-$(date +%Y%m%d-%H%M).tar.xz"
GH_BASE=$(printf 'https://github%s/Touch-N-Stars' '.com')

echo "=========================================================="
echo " Touch 'N' Stars – Update-Builder (.tar.xz)"
echo "=========================================================="
echo "  [1] Nur Touch-N-Stars WebApp (Frontend / UI)"
echo "  [2] Nur N.I.N.A-Plugin-for-Touch-N-Stars (C# Backend)"
echo "  [3] Beide Pakete (WebApp + N.I.N.A-Plugin)"
echo "=========================================================="
read -rp "Welche Pakete sollen gebaut werden? [1/2/3]: " CHOICE

BUILD_WEB=0
BUILD_PLUGIN=0
case "$CHOICE" in
  1) BUILD_WEB=1 ;;
  2) BUILD_PLUGIN=1 ;;
  3) BUILD_WEB=1; BUILD_PLUGIN=1 ;;
  *) echo "Ungueltige Auswahl. Abbruch."; exit 1 ;;
esac

mkdir -p "$WORK_DIR"
rm -rf "$STAGE_DIR"
mkdir -p "$STAGE_DIR/payload"

# Optional vorhandenes Plugin als Basis uebernehmen, damit Einzel-Updates vollstaendig bleiben
EXISTING_PLUGIN=$(find "$HOME/.local/share/NINA/Plugins" -maxdepth 2 -type d -name "Touch-N-Stars" 2>/dev/null | head -n 1)
if [ -n "$EXISTING_PLUGIN" ]; then
  cp -a "$EXISTING_PLUGIN/." "$STAGE_DIR/payload/"
fi

# ----------------------------------------------------------
# 1. Touch-N-Stars WebApp (Vue / Vite)
# ----------------------------------------------------------
if [ "$BUILD_WEB" -eq 1 ]; then
  echo "=== [WebApp] Pruefe Node.js & hole Touch-N-Stars ==="
  NODE_MAJOR=$(node -v 2>/dev/null | sed -E "s/^v([0-9]+).*/\1/" || echo 0)
  if [ "${NODE_MAJOR:-0}" -lt 20 ]; then
    curl -fsSL https://deb.nodesource.com/setup_22.x | sudo -E bash -
    sudo apt-get install -y nodejs
  fi

  if [ ! -d "$WORK_DIR/Touch-N-Stars/.git" ]; then
    git clone "${GH_BASE}/Touch-N-Stars.git" "$WORK_DIR/Touch-N-Stars"
  fi
  cd "$WORK_DIR/Touch-N-Stars"
  git fetch --all --tags --prune
  LATEST_WEB_TAG=$(python3 -c 'import re, subprocess; tags = subprocess.check_output(["git", "tag"]).decode().splitlines(); stable = [(tuple(int(x) for x in m.group(1).split(".")), t) for t in tags if not re.search(r"(alpha|beta|rc|dev|pre|latest)", t, re.I) and (m := re.search(r"(\d+(?:\.\d+){2,3})", t))]; stable.sort(); print(stable[-1][1] if stable else "")')
  if [ -n "$LATEST_WEB_TAG" ]; then
    echo "Nutze letztes WebApp-Release: $LATEST_WEB_TAG"
    git checkout -f "$LATEST_WEB_TAG"
  else
    git checkout -f master && git pull --ff-only
  fi

  python3 -c 'p="src/services/apiPinsService.js src/services/api/core.js src/services/websocketMountControl.js"; s=open(p).read().replace("getINDIDeviceList(device) {\n    const { API_URL } = getUrls();\n    return this._simpleGetRequest(`${API_URL}indi/${device}`);\n  },", "async getINDIDeviceList(device) {\n    const { API_URL } = getUrls();\n    const res = await this._simpleGetRequest(`${API_URL}indi/${device}`);\n    return Array.isArray(res?.Response) ? res : { Success: true, Response: [] };\n  },"); open(p,"w").write(s)'
  npm ci
  npm run build

  # HP-t630-Patches anwenden (VNC Port 5901, PHD2 4:3 Hoehe, Fullscreen-Manifest)
  python3 -c '
import glob, re
for f in glob.glob("dist/assets/vnc-remote-*.js"):
    s = open(f).read().replace("6080", "5901")
    open(f, "w").write(s)
for f in glob.glob("dist/assets/GuidingPage-*.js"):
    s = open(f).read()
    s = s.replace("{top:`80px`,height:`calc(100% - 80px)`}:{top:`0`,height:`100%`}", "{top:`80px`,height:`calc(100% - 80px - var(--above-statusbar, 0px) - var(--status-panel-height, 260px) - 1rem)`}:{top:`0`,height:`calc(100% - var(--status-panel-height, 240px) - 1rem)`}")
    s = s.replace("Math.min(vo,Math.max(yo,t/2))", "Math.min(vo,Math.max(yo,Math.min(t/2,(c.value.height-370)/.75)))")
    open(f, "w").write(s)
for f in glob.glob("dist/*manifest*"):
    s = re.sub(r"\"display\"\s*:\s*\"[^\"]+\"", "\"display\":\"fullscreen\"", open(f).read())
    open(f, "w").write(s)
'

  rm -rf "$STAGE_DIR/payload/app"
  mkdir -p "$STAGE_DIR/payload/app"
  cp -a dist/. "$STAGE_DIR/payload/app/"
fi

# ----------------------------------------------------------
# 2. N.I.N.A-Plugin-for-Touch-N-Stars (C# / .NET)
# ----------------------------------------------------------
if [ "$BUILD_PLUGIN" -eq 1 ]; then
  echo "=== [Plugin] Hole N.I.N.A-Plugin-for-Touch-N-Stars ==="
  if [ ! -d "$WORK_DIR/N.I.N.A-Plugin-for-Touch-N-Stars/.git" ]; then
    git clone "${GH_BASE}/N.I.N.A-Plugin-for-Touch-N-Stars.git" "$WORK_DIR/N.I.N.A-Plugin-for-Touch-N-Stars"
  fi
  cd "$WORK_DIR/N.I.N.A-Plugin-for-Touch-N-Stars"
  git fetch --all --tags --prune
  LATEST_PLG_TAG=$(python3 -c 'import re, subprocess; tags = subprocess.check_output(["git", "tag"]).decode().splitlines(); stable = [(tuple(int(x) for x in m.group(1).split(".")), t) for t in tags if not re.search(r"(alpha|beta|rc|dev|pre|latest)", t, re.I) and (m := re.search(r"(\d+(?:\.\d+){2,3})", t))]; stable.sort(); print(stable[-1][1] if stable else "")')
  if [ -n "$LATEST_PLG_TAG" ]; then
    echo "Nutze letztes Plugin-Release: $LATEST_PLG_TAG"
    git checkout -f "$LATEST_PLG_TAG"
  else
    git checkout -f main && git pull --ff-only
  fi

  CSPROJ=$(find . -maxdepth 2 -name "Touch-N-Stars.csproj" | head -n 1)
  CSPROJ_DIR=$(dirname "$CSPROJ")
  NINA_DLL_DIR=$(dirname "$(find "$HOME/pins" "$HOME" -maxdepth 5 -name "NINA.Astrometry.dll" 2>/dev/null | head -n 1)")
  echo "Nutze NINA/PINS-Assemblies aus: $NINA_DLL_DIR"

  mkdir -p .git/info
  cat << 'SHIM' > "$CSPROJ_DIR/LinuxWpfShim.cs"
namespace System.Windows.Threading {
    public class DispatcherObject { }
}
SHIM
  for excl in Directory.Build.props Directory.Build.targets LinuxWpfShim.cs Touch-N-Stars/Directory.Build.props Touch-N-Stars/Directory.Build.targets Touch-N-Stars/LinuxWpfShim.cs; do
    grep -qxF "$excl" .git/info/exclude 2>/dev/null || echo "$excl" >> .git/info/exclude
  done

  cat << PROPS > "$CSPROJ_DIR/Directory.Build.props"
<Project>
  <PropertyGroup>
    <EnableWindowsTargeting>true</EnableWindowsTargeting>
    <TargetFramework>net10.0</TargetFramework>
  </PropertyGroup>
</Project>
PROPS

  cat << TARGETS > "$CSPROJ_DIR/Directory.Build.targets"
<Project>
  <ItemGroup>
    <ProjectReference Remove="@(ProjectReference)" />
  </ItemGroup>
  <Target Name="AddPinsRefs" BeforeTargets="ResolveAssemblyReferences">
    <ItemGroup>
      <_PinsDlls Include="${NINA_DLL_DIR}/*.dll"
                 Exclude="${NINA_DLL_DIR}/Touch*Stars*.dll;${NINA_DLL_DIR}/System.*.dll;${NINA_DLL_DIR}/Microsoft.*.dll;${NINA_DLL_DIR}/netstandard.dll;${NINA_DLL_DIR}/mscorlib.dll" />
      <_PinsDlls Include="${NINA_DLL_DIR}/System.ComponentModel.Composition.dll;${NINA_DLL_DIR}/System.Configuration.ConfigurationManager.dll;${NINA_DLL_DIR}/System.Windows*.dll;${NINA_DLL_DIR}/Presentation*.dll;${NINA_DLL_DIR}/WindowsBase.dll" />
      <Reference Remove="@(_PinsDlls->'%(Filename)')" />
      <Reference Include="@(_PinsDlls->'%(Filename)')">
        <HintPath>%(_PinsDlls.FullPath)</HintPath>
        <Private>false</Private>
      </Reference>
    </ItemGroup>
  </Target>
</Project>
TARGETS

  sed -i -E 's|<TargetFramework>[^<]+</TargetFramework>|<TargetFramework>net10.0</TargetFramework>|g' "$CSPROJ"
  rm -rf "$STAGE_DIR/plugin-build" "$CSPROJ_DIR/obj" "$CSPROJ_DIR/bin"
  dotnet restore "$CSPROJ"
  dotnet build "$CSPROJ" -c Release \
    -o "$STAGE_DIR/plugin-build"

  # Nur Plugin-Dateien aktualisieren, ohne den gebauten app/-Ordner zu ueberschreiben
  find "$STAGE_DIR/plugin-build" -maxdepth 1 -type f -exec cp -f {} "$STAGE_DIR/payload/" \;
  rm -rf "$STAGE_DIR/plugin-build"
fi

# ----------------------------------------------------------
# 3. Zielrechner-Installer erzeugen & als .tar.xz packen
# ----------------------------------------------------------
cat << 'INST' > "$STAGE_DIR/install-tns-update.sh"
#!/usr/bin/env bash
set -e
BUILD_LOG="$HOME/update-tns-build-$(date +%Y%m%d-%H%M%S).log"
exec > >(tee -a "$BUILD_LOG") 2>&1
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INST_LOG="$HOME/install-tns-update-$(date +%Y%m%d-%H%M%S).log"
exec > >(tee -a "$INST_LOG") 2>&1
INST_LOG="$HOME/install-tns-update-$(date +%Y%m%d-%H%M%S).log"
exec > >(tee -a "$INST_LOG") 2>&1

TARGET_DIR=$(find "$HOME/.local/share/NINA/Plugins" -maxdepth 2 -type d -name "Touch-N-Stars" 2>/dev/null | head -n 1)
[ -z "$TARGET_DIR" ] && TARGET_DIR="$HOME/.local/share/NINA/Plugins/3.0.0/Touch-N-Stars"

if [ -d "$TARGET_DIR" ]; then
  BACKUP_DIR="$HOME/tns-backup-$(date +%Y%m%d-%H%M%S)"
  echo "Sichere bestehendes Plugin nach: $BACKUP_DIR"
  cp -a "$TARGET_DIR" "$BACKUP_DIR"
fi

mkdir -p "$TARGET_DIR"
cp -a "$DIR/payload/." "$TARGET_DIR/"
sed -i "s#n=e?{path:e}:{}#n={path:e||\"$HOME\"}#" "$TARGET_DIR/app/assets/apiService-"*.js 2>/dev/null || true
[ -f "$DIR/TNS-UPDATE-MANIFEST.txt" ] && cp -f "$DIR/TNS-UPDATE-MANIFEST.txt" "$TARGET_DIR/"

echo "=========================================================="
echo " EMPFEHLUNG: Bitte das System einmal komplett neu starten,"
echo " damit PINS, INDI, PHD2 und alle USB-Geraete sauber laufen."
echo "=========================================================="
read -rp "Rechner jetzt neu starten (sudo reboot)? [J/n]: " REBOOT_ANS
case "${REBOOT_ANS:-J}" in
  [jJyY]*) echo "Starte System neu..."; sudo reboot ;;
  *) echo "Neustart uebersprungen. Bitte spaeter manuell ausfuehren: sudo reboot" ;;
esac

echo "Touch-'N'-Stars-Update erfolgreich eingespielt nach: $TARGET_DIR"
INST
chmod +x "$STAGE_DIR/install-tns-update.sh"

echo "=== Packe Update-Archiv (.tar.xz) ==="
tar -cJf "$OUT_FILE" -C /tmp tns-update-pkg
rm -rf "$STAGE_DIR"
ls -lh "$OUT_FILE"

read -rp "Update jetzt auch direkt hier installieren? [J/n]: " DO_INST
case "${DO_INST:-J}" in [jJyY]*) tar -xJf "$OUT_FILE" -C /tmp && /tmp/tns-update-pkg/install-tns-update.sh ;; esac
