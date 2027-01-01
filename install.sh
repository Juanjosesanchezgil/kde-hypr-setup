#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# Instalador portable: KDE Plasma 6 · Ronin Noir + Estética Hyprland
# Compatible con CachyOS y otras distribuciones basadas en Arch Linux
# Uso:
#   ./install.sh [--full | --software-only | --theme-only]
#                [--list-software] [--select-software | --software <lista>]
#                [--skip-packages] [--skip-btrfs] [--skip-disks]
#                [--clean-duplicates | --no-clean-duplicates]
# ==============================================================================

if [[ "$(id -u)" -eq 0 ]]; then
  echo "Error: ejecuta este script como tu usuario normal (NO con sudo)." >&2
  exit 1
fi

MODE=""
LIST_SOFTWARE=false
SELECT_SOFTWARE=false
SOFTWARE_CSV=""
SKIP_PACKAGES=false
SKIP_BTRFS=false
SKIP_DISKS=false
CLEAN_DUPLICATES=""

usage() {
  cat <<'EOF'
Uso: ./install.sh [opciones]

Modos de instalación (si no se indica ninguno, se pregunta interactivamente):
  --full                 Instalar software + tema/configuración KDE Ronin Noir
  --software-only        Instalar solo software (apps, QEMU/libvirt+UFW, Flatpak, AppImages, Battle.net, JCI Drawing)
  --theme-only           Instalar solo tema y configuración KDE (sin apps extra)

Inspección y selección de software:
  --list-software        Mostrar todo el software y dependencias que se instalarán (sin instalar nada)
  --select-software      Abrir el selector interactivo para elegir qué software instalar
  --software <lista>     Instalar solo los bloques indicados separados por coma
                         (ej: --software brave,dev-ai,jci-drawing; usa --list-software para ver los IDs)

Opciones adicionales:
  --skip-packages        No instalar paquetes (pacman/AUR/Flatpak/AppImages)
  --skip-btrfs           Omitir configuración y snapshots de Btrfs/Snapper
  --skip-disks           Omitir asistente interactivo para montar particiones internas
  --clean-duplicates     Desinstalar apps/iconos duplicados sin preguntar
  --no-clean-duplicates  Conservar apps/iconos duplicados sin preguntar
  -h, --help             Mostrar esta ayuda
EOF
}

while (( $# > 0 )); do
  case "$1" in
    --full) MODE="full" ;;
    --software-only) MODE="software" ;;
    --theme-only) MODE="theme" ;;
    --list-software) LIST_SOFTWARE=true ;;
    --select-software) SELECT_SOFTWARE=true ;;
    --software)
      if (( $# < 2 )) || [[ -z "${2:-}" || "$2" == -* ]]; then
        echo "Error: --software requiere una lista separada por comas (ej: --software brave,jci-drawing)." >&2
        exit 1
      fi
      SOFTWARE_CSV="$2"
      shift
      ;;
    --software=*)
      SOFTWARE_CSV="${1#*=}"
      if [[ -z "$SOFTWARE_CSV" ]]; then
        echo "Error: --software= requiere una lista separada por comas." >&2
        exit 1
      fi
      ;;
    --skip-packages) SKIP_PACKAGES=true ;;
    --skip-btrfs) SKIP_BTRFS=true ;;
    --skip-disks) SKIP_DISKS=true ;;
    --clean-duplicates) CLEAN_DUPLICATES="yes" ;;
    --no-clean-duplicates) CLEAN_DUPLICATES="no" ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Opción desconocida: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
  shift
done

if [[ "$MODE" == "theme" ]] && [[ "$SELECT_SOFTWARE" == "true" || -n "$SOFTWARE_CSV" ]]; then
  echo "Error: --select-software y --software no se pueden combinar con --theme-only." >&2
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FILES_DIR="${SCRIPT_DIR}/files"
TARGET_USER="$(id -un)"
BTRFS_ROOT_READY=false
BTRFS_HOME_READY=false
SYSTEM_SYNCED=false
SUDO_KEEPALIVE_PID=""
CLEANUP_PATHS=()

register_cleanup_path() {
  CLEANUP_PATHS+=("$1")
}

cleanup_resources() {
  if [[ -n "${SUDO_KEEPALIVE_PID:-}" ]]; then
    kill "$SUDO_KEEPALIVE_PID" >/dev/null 2>&1 || true
  fi
  local p
  for p in "${CLEANUP_PATHS[@]+"${CLEANUP_PATHS[@]}"}"; do
    if [[ -n "$p" && "$p" != "/" && -e "$p" ]]; then
      rm -rf "$p" >/dev/null 2>&1 || true
    fi
  done
}

trap cleanup_resources EXIT
trap 'cleanup_resources; exit 130' INT
trap 'cleanup_resources; exit 143' TERM

XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
DBUS_SESSION_BUS_ADDRESS="${DBUS_SESSION_BUS_ADDRESS:-unix:path=${XDG_RUNTIME_DIR}/bus}"
export XDG_RUNTIME_DIR DBUS_SESSION_BUS_ADDRESS

# ------------------------------------------------------------------------------
# Detección automática de distribución (CachyOS vs otra distro basada en Arch)
# ------------------------------------------------------------------------------
DISTRO_ID="arch"
DISTRO_PRETTY="Arch Linux"
IS_CACHYOS=false
AUR_HELPER=""

detect_distro_and_helpers() {
  if [[ -r /etc/os-release ]]; then
    # shellcheck disable=SC1091
    source /etc/os-release
    DISTRO_ID="${ID:-arch}"
    DISTRO_PRETTY="${PRETTY_NAME:-${NAME:-Arch Linux}}"
  fi

  if [[ "$DISTRO_ID" == "cachyos" ]] || pacman -Sl cachyos >/dev/null 2>&1; then
    IS_CACHYOS=true
  fi

  if command -v shelly >/dev/null 2>&1; then
    AUR_HELPER="shelly"
  elif command -v paru >/dev/null 2>&1; then
    AUR_HELPER="paru"
  elif command -v yay >/dev/null 2>&1; then
    AUR_HELPER="yay"
  fi
}

# ------------------------------------------------------------------------------
# Catálogo único de software (listado, selección interactiva e instalación)
# ------------------------------------------------------------------------------
SOFTWARE_IDS=(
  brave
  onlyoffice
  dev-ai
  chipass
  virt
  gaming
  pob
  poe-trade
  battlenet
  jci-drawing
  mount-disks
)

declare -A SOFTWARE_LABELS=(
  [brave]="Brave Browser"
  [onlyoffice]="ONLYOFFICE"
  [dev-ai]="Desarrollo e IA"
  [chipass]="Chipass"
  [virt]="Virtualización QEMU/KVM"
  [gaming]="Gaming"
  [pob]="Path of Building (Flatpak)"
  [poe-trade]="AppImages PoE Trade"
  [battlenet]="Battle.net (umu + Proton)"
  [jci-drawing]="JCI Drawing (Wine)"
  [mount-disks]="Asistente de discos"
)

declare -A SOFTWARE_SELECTED=()

init_software_selection() {
  local id
  for id in "${SOFTWARE_IDS[@]}"; do
    SOFTWARE_SELECTED["$id"]="true"
  done
  if [[ "$SKIP_DISKS" == "true" ]]; then
    SOFTWARE_SELECTED[mount-disks]="false"
  fi
}

is_software_selected() {
  [[ "${SOFTWARE_SELECTED[$1]:-false}" == "true" ]]
}

has_any_software_selected() {
  local id
  for id in "${SOFTWARE_IDS[@]}"; do
    if is_software_selected "$id"; then
      return 0
    fi
  done
  return 1
}

software_detail_for() {
  local id="$1"
  case "$id" in
    brave)
      echo "brave-bin (navegador predeterminado + atajo Meta+B)"
      ;;
    onlyoffice)
      echo "onlyoffice-bin (suite ofimática)"
      ;;
    dev-ai)
      if [[ "$IS_CACHYOS" == "true" ]]; then
        echo "github-cli, opencode, opencode-desktop, antigravity, antigravity-cli, visual-studio-code-bin + Git"
      else
        echo "github-cli, opencode, opencode-desktop, antigravity, visual-studio-code-bin + Git"
      fi
      ;;
    chipass)
      echo "chipass (gestor de contraseñas)"
      ;;
    virt)
      if [[ "$IS_CACHYOS" == "true" ]]; then
        echo "virt-manager (fix X11), qemu-desktop, libvirt, edk2-ovmf + red NAT virbr0 y reglas UFW"
      else
        echo "virt-manager (fix X11), qemu-desktop, libvirt, edk2-ovmf, dnsmasq + red NAT virbr0 y reglas UFW"
      fi
      ;;
    gaming)
      if [[ "$IS_CACHYOS" == "true" ]]; then
        echo "cachyos-gaming-applications + ~/.local/bin/heroic-categorize (categorías y catálogo HTML de Heroic)"
      else
        echo "steam, lutris, gamescope, mangohud, lib32-mangohud, goverlay, heroic-games-launcher-bin + heroic-categorize"
      fi
      ;;
    pob)
      if [[ "$IS_CACHYOS" == "true" ]]; then
        echo "flatpak, shelly-flatpak-backend + Flathub: community.pathofbuilding.PathOfBuilding"
      else
        echo "flatpak + Flathub: community.pathofbuilding.PathOfBuilding"
      fi
      ;;
    poe-trade)
      echo "fuse2 + Awakened PoE Trade y Exiled Exchange 2 (últimas releases AppImage de GitHub)"
      ;;
    battlenet)
      if [[ "$IS_CACHYOS" == "true" ]]; then
        echo "umu-launcher, proton-cachyos-slr + Battle.net en ~/.wine-battlenet (lanzador 'battlenet' + menú)"
      else
        echo "umu-launcher + GE-Proton automático + Battle.net en ~/.wine-battlenet (lanzador 'battlenet' + menú)"
      fi
      ;;
    jci-drawing)
      echo "wine, winetricks, 7zip, cabextract + JCI Drawing oficial en ~/.wine-jcid (vcrun2022, corefonts)"
      ;;
    mount-disks)
      if [[ "$IS_CACHYOS" == "true" ]]; then
        echo "asistente interactivo ~/.local/bin/mount-disks + ~/.local/bin/set-games-drive (fstab por UUID, ocultación en Dolphin y biblioteca de juegos)"
      else
        echo "asistente interactivo ~/.local/bin/mount-disks + ~/.local/bin/set-games-drive + partitionmanager"
      fi
      ;;
  esac
}

show_software_catalog() {
  echo "=================================================================="
  echo " Catálogo de software · kde-hypr-setup"
  if [[ "$IS_CACHYOS" == "true" ]]; then
    echo " Distro detectada : ${DISTRO_PRETTY} (modo CachyOS)"
  else
    echo " Distro detectada : ${DISTRO_PRETTY} (modo Arch / derivada)"
  fi
  echo "=================================================================="
  echo ""
  echo "Bloques de software disponibles (modos --full y --software-only):"
  local idx=1 id detail
  for id in "${SOFTWARE_IDS[@]}"; do
    detail="$(software_detail_for "$id")"
    printf "  %2d) %-12s · %s\n" "$idx" "$id" "${SOFTWARE_LABELS[$id]}"
    printf "      %s\n" "$detail"
    idx=$((idx + 1))
  done
  if [[ "$IS_CACHYOS" == "false" ]]; then
    echo ""
    echo "Base adicional en Arch / derivadas (cuando se instala software):"
    echo "  git, base-devel, btrfs-assistant"
  fi
  echo ""
  echo "Dependencias del tema KDE (modos --full y --theme-only):"
  echo "  inter-font, ttf-jetbrains-mono-nerd, tela-circle-icon-theme-dracula,"
  echo "  bibata-cursor-theme, kwin-effect-rounded-corners, kwin-effects-better-blur-dx (AUR),"
  echo "  kitty, starship, fish, fastfetch, libnotify, python"
  if [[ "$IS_CACHYOS" == "false" ]]; then
    echo "  + dolphin, git, base-devel, btrfs-assistant"
  fi
  echo ""
  echo "Ejemplos de uso:"
  echo "  ./install.sh --select-software"
  echo "  ./install.sh --software-only --software brave,dev-ai,jci-drawing"
  echo "  ./install.sh --full --software brave,virt,jci-drawing"
  echo "=================================================================="
}

apply_software_csv() {
  local csv="$1"
  local id
  for id in "${SOFTWARE_IDS[@]}"; do
    SOFTWARE_SELECTED["$id"]="false"
  done

  local raw_items=()
  IFS=',' read -r -a raw_items <<< "$csv"
  local item cleaned matched
  for item in "${raw_items[@]}"; do
    cleaned="${item//[[:space:]]/}"
    cleaned="${cleaned,,}"
    [[ -z "$cleaned" ]] && continue
    case "$cleaned" in
      all|todo|todos)
        for id in "${SOFTWARE_IDS[@]}"; do
          SOFTWARE_SELECTED["$id"]="true"
        done
        continue
        ;;
      none|ninguno)
        for id in "${SOFTWARE_IDS[@]}"; do
          SOFTWARE_SELECTED["$id"]="false"
        done
        continue
        ;;
    esac
    matched=false
    for id in "${SOFTWARE_IDS[@]}"; do
      if [[ "$cleaned" == "$id" ]]; then
        SOFTWARE_SELECTED["$id"]="true"
        matched=true
        break
      fi
    done
    if [[ "$matched" == "false" ]]; then
      echo "Error: identificador de software desconocido '${item}'." >&2
      echo "IDs válidos: ${SOFTWARE_IDS[*]}" >&2
      exit 1
    fi
  done

  if [[ "$SKIP_DISKS" == "true" ]]; then
    SOFTWARE_SELECTED[mount-disks]="false"
  fi
}

select_software_interactive() {
  if [[ ! -t 0 ]]; then
    echo "Aviso: terminal no interactiva; se mantiene la selección actual de software."
    return 0
  fi

  local total="${#SOFTWARE_IDS[@]}"
  while true; do
    echo ""
    echo "==> Selecciona qué software quieres instalar:"
    local idx=1 id mark detail
    for id in "${SOFTWARE_IDS[@]}"; do
      if is_software_selected "$id"; then
        mark="x"
      else
        mark=" "
      fi
      detail="$(software_detail_for "$id")"
      printf "  [%s] %2d) %-12s · %s\n" "$mark" "$idx" "$id" "${SOFTWARE_LABELS[$id]}"
      printf "          %s\n" "$detail"
      idx=$((idx + 1))
    done
    echo ""
    echo "  • Números para activar/desactivar (ej: '6 7 8')"
    echo "  • 'solo 1 3 9' para marcar únicamente esos bloques"
    echo "  • 'todo' / 'ninguno' · 'q' para cancelar · Enter para confirmar"
    local reply=""
    if ! read -r -p "Selección: " reply; then
      echo ""
      echo "Instalación cancelada."
      exit 0
    fi

    if [[ -z "${reply//[[:space:]]/}" ]]; then
      break
    fi

    local normalized="${reply//,/ }"
    local tokens=()
    read -r -a tokens <<< "$normalized" || true
    if (( ${#tokens[@]} == 0 )); then
      continue
    fi
    local first="${tokens[0],,}"

    case "$first" in
      q|quit|salir|exit)
        echo "Instalación cancelada por el usuario."
        exit 0
        ;;
      todo|todos|all)
        for id in "${SOFTWARE_IDS[@]}"; do
          SOFTWARE_SELECTED["$id"]="true"
        done
        continue
        ;;
      ninguno|none)
        for id in "${SOFTWARE_IDS[@]}"; do
          SOFTWARE_SELECTED["$id"]="false"
        done
        continue
        ;;
      solo|only)
        if (( ${#tokens[@]} < 2 )); then
          echo "Aviso: indica qué números quieres conservar (ej: 'solo 1 3 9')."
          continue
        fi
        local valid_solo=()
        local t
        for t in "${tokens[@]:1}"; do
          if [[ "$t" =~ ^[0-9]+$ ]] && (( t >= 1 && t <= total )); then
            valid_solo+=("$t")
          else
            echo "Aviso: valor no válido '${t}' (usa números del 1 al ${total})."
          fi
        done
        if (( ${#valid_solo[@]} == 0 )); then
          continue
        fi
        for id in "${SOFTWARE_IDS[@]}"; do
          SOFTWARE_SELECTED["$id"]="false"
        done
        for t in "${valid_solo[@]}"; do
          id="${SOFTWARE_IDS[$((t - 1))]}"
          SOFTWARE_SELECTED["$id"]="true"
        done
        continue
        ;;
    esac

    local tok
    for tok in "${tokens[@]}"; do
      if [[ "$tok" =~ ^[0-9]+$ ]] && (( tok >= 1 && tok <= total )); then
        id="${SOFTWARE_IDS[$((tok - 1))]}"
        if is_software_selected "$id"; then
          SOFTWARE_SELECTED["$id"]="false"
        else
          SOFTWARE_SELECTED["$id"]="true"
        fi
      else
        echo "Aviso: opción no válida '${tok}' (usa números del 1 al ${total})."
      fi
    done
  done
}

print_selected_software_summary() {
  local selected_names=()
  local skipped_names=()
  local id
  for id in "${SOFTWARE_IDS[@]}"; do
    if is_software_selected "$id"; then
      selected_names+=("${id}")
    else
      skipped_names+=("${id}")
    fi
  done

  if (( ${#selected_names[@]} > 0 )); then
    echo "==> Software a instalar (${#selected_names[@]}/${#SOFTWARE_IDS[@]}): ${selected_names[*]}"
  else
    echo "==> Software a instalar: ninguno seleccionado"
  fi
  if (( ${#skipped_names[@]} > 0 )); then
    echo "==> Software omitido : ${skipped_names[*]}"
  fi
}

select_install_mode() {
  echo "=================================================================="
  echo " kde-hypr-setup · Instalador portable"
  if [[ "$IS_CACHYOS" == "true" ]]; then
    echo " Distro detectada : ${DISTRO_PRETTY} (modo CachyOS)"
  else
    echo " Distro detectada : ${DISTRO_PRETTY} (modo Arch / derivada)"
  fi
  echo " Helper AUR       : ${AUR_HELPER:-ninguno detectado}"
  echo "=================================================================="
  echo ""

  if [[ -z "$MODE" ]]; then
    if [[ "$SKIP_PACKAGES" == "true" && "$SELECT_SOFTWARE" == "false" && -z "$SOFTWARE_CSV" ]]; then
      MODE="theme"
    elif [[ -n "$SOFTWARE_CSV" ]]; then
      MODE="software"
    elif [[ -t 0 ]]; then
      while [[ -z "$MODE" ]]; do
        echo "¿Qué deseas instalar?"
        echo "  1) Completo (Software + Tema KDE Ronin Noir / Hyprland) [por defecto]"
        echo "  2) Solo software (apps, QEMU/libvirt + UFW, Flatpak, AppImages, Battle.net y JCI Drawing; sin tocar KDE)"
        if [[ "$SELECT_SOFTWARE" == "false" ]]; then
          echo "  3) Solo tema KDE (apariencia Ronin Noir, barra, Krohnkite, Kitty/Fish/Starship y atajos)"
        fi
        echo "  4) Ver lista detallada de todo lo que se instala"
        echo ""
        local choice=""
        if [[ "$SELECT_SOFTWARE" == "true" ]]; then
          if ! read -r -p "Elige una opción [1/2/4]: " choice; then
            echo ""
            echo "Instalación cancelada."
            exit 0
          fi
        else
          if ! read -r -p "Elige una opción [1/2/3/4]: " choice; then
            echo ""
            echo "Instalación cancelada."
            exit 0
          fi
        fi
        case "${choice:-1}" in
          1) MODE="full" ;;
          2) MODE="software" ;;
          3)
            if [[ "$SELECT_SOFTWARE" == "true" ]]; then
              echo "Opción no disponible junto con --select-software." >&2
            else
              MODE="theme"
            fi
            ;;
          4)
            echo ""
            show_software_catalog
            echo ""
            ;;
          *)
            echo "Opción no válida: ${choice}" >&2
            exit 1
            ;;
        esac
      done
      echo ""
    else
      MODE="full"
    fi
  fi

  INSTALL_SOFTWARE=false
  INSTALL_THEME=false
  case "$MODE" in
    full)
      INSTALL_SOFTWARE=true
      INSTALL_THEME=true
      ;;
    software)
      INSTALL_SOFTWARE=true
      ;;
    theme)
      INSTALL_THEME=true
      ;;
  esac

  echo "==> Modo seleccionado: ${MODE} (software=${INSTALL_SOFTWARE}, tema=${INSTALL_THEME})"

  if [[ "$INSTALL_SOFTWARE" == "true" ]]; then
    init_software_selection
    if [[ -n "$SOFTWARE_CSV" ]]; then
      apply_software_csv "$SOFTWARE_CSV"
    fi
    if [[ "$SELECT_SOFTWARE" == "true" ]]; then
      select_software_interactive
    elif [[ -z "$SOFTWARE_CSV" && -t 0 && "$SKIP_PACKAGES" == "false" ]]; then
      local sw_mode=""
      if ! read -r -p "¿Instalar todo el software por defecto [S] o elegir qué instalar [e]? [S/e]: " sw_mode; then
        echo ""
        echo "Instalación cancelada."
        exit 0
      fi
      case "${sw_mode,,}" in
        e|elegir|s-*|sel|select|seleccionar)
          select_software_interactive
          ;;
      esac
    fi
    print_selected_software_summary
  fi
}

# Instala una lista de paquetes separando automáticamente repos oficiales/CachyOS vs AUR
install_packages_smart() {
  local sync_pkgs=()
  local aur_pkgs=()
  local pkg

  for pkg in "$@"; do
    [[ -z "$pkg" ]] && continue
    if pacman -Si "$pkg" >/dev/null 2>&1; then
      sync_pkgs+=("$pkg")
    else
      aur_pkgs+=("$pkg")
    fi
  done

  if (( ${#sync_pkgs[@]} > 0 )); then
    echo "    -> Repositorios (pacman): ${sync_pkgs[*]}"
    sudo pacman -S --needed --noconfirm "${sync_pkgs[@]}"
  fi

  if (( ${#aur_pkgs[@]} > 0 )); then
    # Re-detectar helper por si se acaba de instalar en este paso
    if [[ -z "$AUR_HELPER" ]]; then
      if command -v shelly >/dev/null 2>&1; then
        AUR_HELPER="shelly"
      elif command -v paru >/dev/null 2>&1; then
        AUR_HELPER="paru"
      elif command -v yay >/dev/null 2>&1; then
        AUR_HELPER="yay"
      fi
    fi

    echo "    -> AUR (${AUR_HELPER:-manual}): ${aur_pkgs[*]}"
    local aur_ok=false
    case "$AUR_HELPER" in
      shelly)
        if shelly install aur --needed --no-confirm "${aur_pkgs[@]}"; then
          aur_ok=true
        fi
        ;;
      paru)
        if paru -S --needed --noconfirm "${aur_pkgs[@]}"; then
          aur_ok=true
        fi
        ;;
      yay)
        if yay -S --needed --noconfirm "${aur_pkgs[@]}"; then
          aur_ok=true
        fi
        ;;
      *)
        echo "Aviso: no se encontró shelly, paru ni yay. Instala manualmente desde AUR: ${aur_pkgs[*]}"
        aur_ok=true
        ;;
    esac

    # Si falló un lote de varios paquetes AUR, reintentar uno a uno para no bloquear el resto
    if [[ "$aur_ok" == "false" ]]; then
      if (( ${#aur_pkgs[@]} > 1 )); then
        echo "    Aviso: el lote AUR falló; reintentando paquete a paquete..."
        for pkg in "${aur_pkgs[@]}"; do
          case "$AUR_HELPER" in
            shelly)
              shelly install aur --needed --no-confirm "$pkg" || \
                echo "    Aviso: falló el paquete AUR '${pkg}' con shelly."
              ;;
            paru)
              paru -S --needed --noconfirm "$pkg" || \
                echo "    Aviso: falló el paquete AUR '${pkg}' con paru."
              ;;
            yay)
              yay -S --needed --noconfirm "$pkg" || \
                echo "    Aviso: falló el paquete AUR '${pkg}' con yay."
              ;;
          esac
        done
      else
        echo "Aviso: falló el paquete AUR con ${AUR_HELPER}: ${aur_pkgs[*]}"
      fi
    fi
  fi
}

# Fuerza la recompilación desde AUR de un paquete (útil cuando un efecto C++ de KWin no coincide en ABI)
rebuild_aur_package() {
  local pkg="$1"
  if [[ -z "$AUR_HELPER" ]]; then
    if command -v shelly >/dev/null 2>&1; then
      AUR_HELPER="shelly"
    elif command -v paru >/dev/null 2>&1; then
      AUR_HELPER="paru"
    elif command -v yay >/dev/null 2>&1; then
      AUR_HELPER="yay"
    fi
  fi

  case "$AUR_HELPER" in
    shelly)
      shelly install aur --no-confirm "$pkg" || return 1
      ;;
    paru)
      paru -S --rebuild --noconfirm "$pkg" || return 1
      ;;
    yay)
      yay -S --rebuild --noconfirm "$pkg" || return 1
      ;;
    *)
      echo "Aviso: instala/recompila manualmente desde AUR: ${pkg}"
      return 1
      ;;
  esac
}

# ------------------------------------------------------------------------------
# Btrfs / Snapper (red de seguridad antes y después)
# ------------------------------------------------------------------------------
setup_btrfs_snapper_pre() {
  if [[ "$SKIP_BTRFS" == "true" ]]; then
    echo "==> [Btrfs] Saltando configuración Btrfs/Snapper (--skip-btrfs)."
    return 0
  fi

  local root_fs home_fs
  root_fs="$(findmnt -no FSTYPE / 2>/dev/null || true)"
  home_fs="$(findmnt -no FSTYPE /home 2>/dev/null || true)"

  if [[ "$root_fs" != "btrfs" ]]; then
    echo "==> [Btrfs] Raíz no es Btrfs (${root_fs:-desconocido}); se omite Snapper."
    return 0
  fi

  if ! command -v snapper >/dev/null 2>&1; then
    if [[ "$SKIP_PACKAGES" == "false" ]]; then
      echo "==> [Btrfs] Sincronizando sistema e instalando snapper para snapshots Btrfs..."
      sudo pacman -Syu --needed --noconfirm snapper
      SYSTEM_SYNCED=true
    else
      echo "==> [Btrfs] snapper no está instalado; se omite configuración Btrfs."
      return 0
    fi
  fi

  echo "==> [Btrfs] Configurando Snapper (root + home) y creando snapshots FIJOS previos..."

  if ! sudo test -f /etc/snapper/configs/root; then
    sudo snapper -c root create-config / || \
      echo "    Aviso: no se pudo crear la configuración de Snapper para '/' (¿existe /.snapshots previo?)."
  fi
  if sudo test -f /etc/snapper/configs/root; then
    sudo snapper -c root set-config \
      TIMELINE_CREATE=yes \
      TIMELINE_CLEANUP=yes \
      TIMELINE_LIMIT_HOURLY=4 \
      TIMELINE_LIMIT_DAILY=5 \
      TIMELINE_LIMIT_WEEKLY=2 \
      TIMELINE_LIMIT_MONTHLY=1 \
      TIMELINE_LIMIT_YEARLY=0 \
      NUMBER_CLEANUP=yes \
      NUMBER_LIMIT=15 \
      NUMBER_LIMIT_IMPORTANT=10 \
      SPACE_LIMIT=0.5 \
      FREE_LIMIT=0.2
    BTRFS_ROOT_READY=true
  fi

  if [[ "$home_fs" == "btrfs" ]]; then
    if ! sudo test -f /etc/snapper/configs/home; then
      sudo snapper -c home create-config /home || true
    fi
    if sudo test -f /etc/snapper/configs/home; then
      sudo snapper -c home set-config \
        ALLOW_USERS="${TARGET_USER}" \
        SYNC_ACL=yes \
        TIMELINE_CREATE=yes \
        TIMELINE_CLEANUP=yes \
        TIMELINE_LIMIT_HOURLY=6 \
        TIMELINE_LIMIT_DAILY=7 \
        TIMELINE_LIMIT_WEEKLY=4 \
        TIMELINE_LIMIT_MONTHLY=2 \
        TIMELINE_LIMIT_YEARLY=0 \
        NUMBER_CLEANUP=yes \
        NUMBER_LIMIT=10 \
        NUMBER_LIMIT_IMPORTANT=10 \
        SPACE_LIMIT=0.5 \
        FREE_LIMIT=0.2
      BTRFS_HOME_READY=true
    fi
  fi

  sudo systemctl enable --now snapper-timeline.timer snapper-cleanup.timer || true

  if [[ "$BTRFS_ROOT_READY" == "true" ]]; then
    sudo snapper -c root create --type single \
      --description "FIJO: Antes de kde-hypr-setup (${MODE})" \
      --userdata "important=yes" || \
      echo "    Aviso: no se pudo crear snapshot previo de Snapper para root."
  fi
  if [[ "$BTRFS_HOME_READY" == "true" ]]; then
    sudo snapper -c home create --type single \
      --description "FIJO: Antes de kde-hypr-setup (${MODE})" \
      --userdata "important=yes" || \
      echo "    Aviso: no se pudo crear snapshot previo de Snapper para home."
  fi
}

setup_btrfs_snapper_post() {
  if [[ "$SKIP_BTRFS" == "true" ]]; then
    return 0
  fi
  if [[ "$BTRFS_ROOT_READY" == "true" ]]; then
    echo "==> [Btrfs] Creando snapshot FIJO post-instalación de sistema (root)..."
    sudo snapper -c root create --type single \
      --description "FIJO: kde-hypr-setup (${MODE}) instalado" \
      --userdata "important=yes" || \
      echo "    Aviso: no se pudo crear snapshot post-instalación de Snapper para root."
  fi
  if [[ "$BTRFS_HOME_READY" == "true" ]]; then
    echo "==> [Btrfs] Creando snapshot FIJO post-instalación de usuario (home)..."
    sudo snapper -c home create --type single \
      --description "FIJO: kde-hypr-setup (${MODE}) instalado" \
      --userdata "important=yes" || \
      echo "    Aviso: no se pudo crear snapshot post-instalación de Snapper para home."
  fi
  if command -v limine-snapper-sync >/dev/null 2>&1; then
    sudo limine-snapper-sync || true
  fi
}

# ------------------------------------------------------------------------------
# Software: paquetes, QEMU/libvirt + UFW, Flatpak y AppImages PoE
# ------------------------------------------------------------------------------
install_theme_dependencies() {
  if [[ "$SKIP_PACKAGES" == "true" ]]; then
    echo "==> [Paquetes tema] Saltando instalación de dependencias (--skip-packages)."
    return 0
  fi

  echo "==> [Paquetes tema] Instalando fuentes, iconos, cursor, terminal y efectos KWin..."
  local theme_pkgs=(
    inter-font
    ttf-jetbrains-mono-nerd
    tela-circle-icon-theme-dracula
    bibata-cursor-theme
    kwin-effect-rounded-corners
    kitty
    starship
    fish
    fastfetch
    libnotify
    python
  )

  if [[ "$IS_CACHYOS" == "false" ]]; then
    # En Arch puro asegurar Dolphin (atajo Meta+E) y utilidades base para AUR/Btrfs
    theme_pkgs+=(dolphin git base-devel btrfs-assistant)
  fi

  install_packages_smart "${theme_pkgs[@]}"

  # Better Blur DX (AUR): se instala aparte para no bloquear el resto si cambia ABI de KWin
  echo "    -> Intentando instalar Better Blur DX (kwin-effects-better-blur-dx)..."
  install_packages_smart kwin-effects-better-blur-dx || true
}

install_user_software() {
  if [[ "$SKIP_PACKAGES" == "true" ]]; then
    echo "==> [Software] Saltando instalación de software (--skip-packages)."
    return 0
  fi

  local app_pkgs=()

  if is_software_selected brave; then
    app_pkgs+=(brave-bin)
  fi
  if is_software_selected onlyoffice; then
    app_pkgs+=(onlyoffice-bin)
  fi
  if is_software_selected dev-ai; then
    app_pkgs+=(github-cli opencode opencode-desktop antigravity visual-studio-code-bin)
    if [[ "$IS_CACHYOS" == "true" ]]; then
      app_pkgs+=(antigravity-cli)
    fi
  fi
  if is_software_selected chipass; then
    app_pkgs+=(chipass)
  fi
  if is_software_selected pob; then
    app_pkgs+=(flatpak)
    if [[ "$IS_CACHYOS" == "true" ]]; then
      app_pkgs+=(shelly-flatpak-backend)
    fi
  fi
  if is_software_selected poe-trade; then
    app_pkgs+=(fuse2 curl python)
  fi
  if is_software_selected battlenet; then
    app_pkgs+=(curl python)
    if [[ "$IS_CACHYOS" == "true" ]]; then
      app_pkgs+=(umu-launcher proton-cachyos-slr)
    elif pacman -Sl multilib >/dev/null 2>&1; then
      app_pkgs+=(umu-launcher)
    else
      echo "Aviso: el repositorio [multilib] no está activado en /etc/pacman.conf."
      echo "       Actívalo para instalar 'umu-launcher' y ejecutar Battle.net en esta distro Arch."
    fi
  fi
  if is_software_selected virt; then
    app_pkgs+=(virt-manager qemu-desktop libvirt edk2-ovmf)
    if [[ "$IS_CACHYOS" == "false" ]]; then
      app_pkgs+=(dnsmasq)
    fi
  fi
  if is_software_selected jci-drawing; then
    app_pkgs+=(wine winetricks 7zip cabextract curl python)
  fi
  if is_software_selected mount-disks; then
    app_pkgs+=(python)
    if [[ "$IS_CACHYOS" == "false" ]]; then
      app_pkgs+=(partitionmanager)
    fi
  fi
  if is_software_selected gaming; then
    if [[ "$IS_CACHYOS" == "true" ]]; then
      app_pkgs+=(cachyos-gaming-applications)
    else
      app_pkgs+=(
        lutris
        gamescope
        mangohud
        goverlay
        heroic-games-launcher-bin
      )
      if pacman -Sl multilib >/dev/null 2>&1; then
        app_pkgs+=(steam lib32-mangohud)
      else
        echo "Aviso: el repositorio [multilib] no está activado en /etc/pacman.conf."
        echo "       Actívalo para instalar 'steam' y 'lib32-mangohud' en esta distro Arch."
      fi
    fi
  fi

  if (( ${#app_pkgs[@]} == 0 )); then
    echo "==> [Software] No hay paquetes de software seleccionados para instalar."
    return 0
  fi

  if [[ "$IS_CACHYOS" == "false" ]]; then
    app_pkgs+=(git base-devel btrfs-assistant)
  fi

  # Deduplicar manteniendo orden
  local dedup_pkgs=()
  declare -A seen_pkgs=()
  local pkg
  for pkg in "${app_pkgs[@]}"; do
    if [[ -z "${seen_pkgs[$pkg]:-}" ]]; then
      seen_pkgs["$pkg"]=1
      dedup_pkgs+=("$pkg")
    fi
  done

  echo "==> [Software] Instalando aplicaciones seleccionadas..."
  install_packages_smart "${dedup_pkgs[@]}"

  if is_software_selected brave && [[ -f /usr/share/applications/brave-browser.desktop ]]; then
    xdg-settings set default-web-browser brave-browser.desktop >/dev/null 2>&1 || true
  fi
}

configure_libvirt_and_ufw() {
  if ! command -v virsh >/dev/null 2>&1; then
    return 0
  fi

  echo "==> [QEMU/libvirt] Habilitando libvirtd, grupo libvirt, red NAT y reglas UFW..."
  sudo systemctl enable --now libvirtd.socket libvirtd.service || true
  sudo usermod -aG libvirt "$TARGET_USER" || true

  # Activar y dejar en autostart la red NAT 'default' (virbr0 · 192.168.122.0/24)
  # Si esta máquina YA tiene una IP en 192.168.122.0/24 (típico al probar dentro de una VM KVM),
  # omitir iniciar 'default' para no provocar colisión de subred con la puerta de enlace del host.
  sleep 1
  if ip -4 -o addr show 2>/dev/null | awk '$2 != "virbr0" {print $4}' | grep -q '^192\.168\.122\.'; then
    echo "    Aviso: esta máquina ya usa la subred 192.168.122.0/24 (VM anidada)."
    echo "           Se omite activar la red 'default' de libvirt para evitar pérdida de red."
  elif sudo virsh net-info default >/dev/null 2>&1; then
    sudo virsh net-autostart default >/dev/null 2>&1 || true
    sudo virsh net-start default >/dev/null 2>&1 || true
  fi

  # Reglas portables en UFW (sin fijar interfaz física para funcionar en Ethernet y Wi-Fi)
  if command -v ufw >/dev/null 2>&1; then
    if sudo env LC_ALL=C ufw status 2>/dev/null | grep -q '^Status: active' || systemctl is-enabled ufw.service >/dev/null 2>&1; then
      echo "    -> Aplicando reglas UFW para virbr0 (DHCP 67, DNS 53, NAT forwarding)..."
      sudo ufw allow in on virbr0 to any port 67 proto udp comment "libvirt DHCP" >/dev/null || true
      sudo ufw allow in on virbr0 from 192.168.122.0/24 to 192.168.122.1 port 53 proto udp comment "libvirt DNS UDP" >/dev/null || true
      sudo ufw allow in on virbr0 from 192.168.122.0/24 to 192.168.122.1 port 53 proto tcp comment "libvirt DNS TCP" >/dev/null || true
      sudo ufw route allow in on virbr0 from 192.168.122.0/24 comment "libvirt NAT" >/dev/null || true
    fi
  fi
  # Evitar crash de GTK3+SPICE en Wayland al redimensionar ventanas dentro de VMs ("Error flushing display")
  if [[ -f /usr/share/applications/virt-manager.desktop ]]; then
    mkdir -p "${HOME}/.local/share/applications"
    sed 's|^Exec=virt-manager$|Exec=env GDK_BACKEND=x11 virt-manager|' \
      /usr/share/applications/virt-manager.desktop > "${HOME}/.local/share/applications/virt-manager.desktop"
  fi
}

install_flatpak_apps() {
  if [[ "$SKIP_PACKAGES" == "true" ]]; then
    return 0
  fi
  if ! command -v flatpak >/dev/null 2>&1; then
    return 0
  fi

  echo "==> [Flatpak] Configurando Flathub e instalando Path of Building..."
  sudo flatpak --system remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo || true
  sudo flatpak --system install -y --noninteractive flathub community.pathofbuilding.PathOfBuilding || \
    echo "Aviso: no se pudo instalar Path of Building vía Flatpak (revisa tu conexión a Flathub)."
}

install_github_appimage() {
  local repo="$1"
  local display_name="$2"
  local desktop_slug="$3"
  local prefix_glob="$4"
  local extra_args="${5:-}"

  mkdir -p "${HOME}/.local/bin" "${HOME}/.local/share/applications"

  if compgen -G "${HOME}/.local/bin/${prefix_glob}*.AppImage" >/dev/null 2>&1; then
    echo "    -> ${display_name} ya existe en ~/.local/bin; se omite descarga."
    return 0
  fi
  if command -v shelly >/dev/null 2>&1 && shelly list appimage 2>/dev/null | grep -qiE "${desktop_slug}|${prefix_glob}"; then
    echo "    -> ${display_name} ya está gestionado por Shelly; se omite descarga."
    return 0
  fi

  echo "    -> Buscando última release de ${display_name} (${repo})..."
  local dl_info dl_url asset_name
  dl_info="$(python3 - "$repo" << 'PYEOF'
import json, sys, urllib.request

repo = sys.argv[1]
url = f"https://api.github.com/repos/{repo}/releases/latest"
req = urllib.request.Request(url, headers={"User-Agent": "kde-hypr-setup"})
try:
    with urllib.request.urlopen(req, timeout=20) as resp:
        data = json.load(resp)
except Exception:
    sys.exit(0)

assets = data.get("assets", [])
picked = None
for a in assets:
    name = a.get("name", "")
    low = name.lower()
    if low.endswith(".appimage") and not any(arch in low for arch in ("arm64", "aarch64", "armv7")):
        picked = a
        break

if picked:
    print(picked["browser_download_url"])
    print(picked["name"])
PYEOF
  )"

  dl_url="$(printf '%s\n' "$dl_info" | sed -n '1p')"
  asset_name="$(printf '%s\n' "$dl_info" | sed -n '2p')"

  if [[ -z "$dl_url" || -z "$asset_name" ]]; then
    echo "    Aviso: no se pudo obtener la URL de ${display_name} desde GitHub."
    return 0
  fi

  local tmp_dir tmp_file
  tmp_dir="$(mktemp -d)"
  register_cleanup_path "$tmp_dir"
  tmp_file="${tmp_dir}/${asset_name}"
  echo "    -> Descargando ${asset_name}..."
  if ! curl -fsSL -L "$dl_url" -o "$tmp_file"; then
    echo "    Aviso: falló la descarga de ${display_name}."
    rm -rf "$tmp_dir"
    return 0
  fi
  chmod +x "$tmp_file"

  if command -v shelly >/dev/null 2>&1; then
    if shelly install appimage "$tmp_file" --no-confirm >/dev/null 2>&1; then
      rm -rf "$tmp_dir"
      echo "    -> ${display_name} integrado con Shelly."
      return 0
    fi
  fi

  # Fallback portable sin Shelly: copiar a ~/.local/bin y crear .desktop
  local target_file="${HOME}/.local/bin/${asset_name}"
  mv -f "$tmp_file" "$target_file"
  rm -rf "$tmp_dir"
  chmod +x "$target_file"

  local exec_cmd="\"${target_file}\" %U"
  if [[ -n "${extra_args// /}" ]]; then
    exec_cmd="\"${target_file}\" ${extra_args% } %U"
  fi

  cat <<EOF > "${HOME}/.local/share/applications/${desktop_slug}.desktop"
[Desktop Entry]
Name=${display_name}
Exec=${exec_cmd}
Terminal=false
Type=Application
Categories=Utility;Game;
EOF
  echo "    -> ${display_name} instalado en ${target_file}."
}

install_poe_appimages() {
  if [[ "$SKIP_PACKAGES" == "true" ]]; then
    return 0
  fi
  if ! command -v curl >/dev/null 2>&1 || ! command -v python3 >/dev/null 2>&1; then
    echo "Aviso: se requiere curl y python3 para descargar los AppImages de PoE."
    return 0
  fi

  echo "==> [AppImages] Instalando herramientas de Path of Exile..."
  install_github_appimage "SnosMe/awakened-poe-trade" "Awakened PoE Trade" "awakened-poe-trade" "Awakened-PoE-Trade" ""
  install_github_appimage "Kvan7/Exiled-Exchange-2" "Exiled Exchange 2" "exiled-exchange-2" "Exiled-Exchange-2" "--sandbox"
}

install_jci_drawing() {
  if [[ "$SKIP_PACKAGES" == "true" ]]; then
    return 0
  fi

  local missing_tools=()
  local tool
  for tool in wine winetricks cabextract 7z curl python3; do
    if ! command -v "$tool" >/dev/null 2>&1; then
      missing_tools+=("$tool")
    fi
  done
  if (( ${#missing_tools[@]} > 0 )); then
    echo "Aviso: faltan herramientas para instalar JCI Drawing (${missing_tools[*]})."
    return 0
  fi

  local wine_prefix="${HOME}/.wine-jcid"
  local app_dir="${wine_prefix}/drive_c/Program Files/JCI Drawing"
  local app_exe="${app_dir}/JCI Drawing.exe"
  local icon_dir="${HOME}/.local/share/icons/hicolor/256x256/apps"
  local icon_path="${icon_dir}/jci-drawing.png"
  local launcher_path="${HOME}/.local/bin/jci-drawing"
  local desktop_path="${HOME}/.local/share/applications/jci-drawing.desktop"

  echo "==> [Wine] Instalando JCI Drawing (esquemáticos JCID)..."
  mkdir -p "${HOME}/.local/bin" "${HOME}/.local/share/applications" "${icon_dir}"

  if [[ -f "$app_exe" ]]; then
    echo "    -> JCI Drawing ya está instalado en ${app_dir}; se omite descarga."
  else
    local dl_page_url="https://www.jcprogrammer.com/download/"
    local dl_url=""
    dl_url="$(python3 - "$dl_page_url" << 'PYEOF'
import re, sys, urllib.request

page_url = sys.argv[1]
fallback = "https://www.jcprogrammer.com/downloading/25/"
req = urllib.request.Request(page_url, headers={"User-Agent": "Mozilla/5.0"})
try:
    with urllib.request.urlopen(req, timeout=20) as resp:
        html = resp.read().decode("utf-8", errors="ignore")
except Exception:
    print(fallback)
    sys.exit(0)

m = re.search(
    r'JCI\s+Drawing\s*\([^)]*WIN[^)]*\)[\s\S]{0,400}?href=["\']([^"\']*downloading/\d+/?)["\']',
    html,
    re.IGNORECASE,
)
if m:
    href = m.group(1)
    if href.startswith("http"):
        print(href)
    else:
        print("https://www.jcprogrammer.com/" + href.lstrip("/"))
else:
    print(fallback)
PYEOF
    )"

    local tmp_dir tmp_exe tmp_unpack
    tmp_dir="$(mktemp -d)"
    register_cleanup_path "$tmp_dir"
    tmp_exe="${tmp_dir}/JCI_Drawing_setupEn.exe"
    tmp_unpack="${tmp_dir}/unpacked"

    echo "    -> Descargando instalador oficial de JCI Drawing..."
    if ! curl -fsSL -L "$dl_url" -o "$tmp_exe"; then
      echo "    Aviso: falló la descarga de JCI Drawing desde ${dl_url}."
      rm -rf "$tmp_dir"
      return 0
    fi

    echo "    -> Extrayendo paquete de la aplicación..."
    mkdir -p "$tmp_unpack"
    if ! 7z x -y "-o${tmp_unpack}" "$tmp_exe" app.7z >/dev/null 2>&1 || [[ ! -f "${tmp_unpack}/app.7z" ]]; then
      echo "    Aviso: no se pudo extraer app.7z del instalador de JCI Drawing."
      rm -rf "$tmp_dir"
      return 0
    fi

    if [[ ! -f "${wine_prefix}/system.reg" ]]; then
      echo "    -> Inicializando prefijo aislado de Wine (${wine_prefix})..."
      WINEPREFIX="$wine_prefix" WINEDLLOVERRIDES="mscoree,mshtml=" wineboot --init >/dev/null 2>&1 || true
      WINEPREFIX="$wine_prefix" wineserver -w >/dev/null 2>&1 || true
    fi

    mkdir -p "$app_dir"
    if ! 7z x -y "-o${app_dir}" "${tmp_unpack}/app.7z" >/dev/null 2>&1; then
      echo "    Aviso: falló la extracción de archivos de JCI Drawing en ${app_dir}."
      rm -rf "$tmp_dir"
      return 0
    fi
    rm -rf "$tmp_dir"

    if [[ ! -f "$app_exe" ]]; then
      echo "    Aviso: no se encontró '${app_exe}' tras extraer app.7z; revisa el paquete descargado."
      return 0
    fi
  fi

  local wt_log="${wine_prefix}/winetricks.log"
  local wt_verbs=()
  local verb
  for verb in vcrun2022 corefonts; do
    if ! grep -qx "$verb" "$wt_log" 2>/dev/null; then
      wt_verbs+=("$verb")
    fi
  done
  if (( ${#wt_verbs[@]} > 0 )); then
    if [[ -z "${DISPLAY:-}" && -z "${WAYLAND_DISPLAY:-}" ]]; then
      echo "    Aviso: sin sesión gráfica activa (DISPLAY/WAYLAND_DISPLAY); si vcrun2022 falla, reejecuta en entorno gráfico."
    fi
    echo "    -> Instalando dependencias de Windows (${wt_verbs[*]}) con winetricks..."
    WINEPREFIX="$wine_prefix" WINEDLLOVERRIDES="mscoree,mshtml=" winetricks -q "${wt_verbs[@]}" || \
      echo "    Aviso: winetricks reportó errores instalando ${wt_verbs[*]}."
  fi

  if [[ -f "${app_dir}/JCI Drawing.ico" ]]; then
    python3 - "${app_dir}/JCI Drawing.ico" "$icon_path" << 'PYEOF'
import struct, sys

ico_path, png_path = sys.argv[1], sys.argv[2]
try:
    with open(ico_path, "rb") as fh:
        data = fh.read()
    _, _, count = struct.unpack("<HHH", data[:6])
    best = None
    for i in range(count):
        w, h, _, _, _, _, size, offset = struct.unpack("<BBBBHHII", data[6 + i * 16 : 22 + i * 16])
        w = w or 256
        chunk = data[offset : offset + size]
        if chunk.startswith(b"\x89PNG") and (best is None or w > best[0]):
            best = (w, chunk)
    if best:
        with open(png_path, "wb") as out:
            out.write(best[1])
except Exception:
    pass
PYEOF
  fi

  cat <<'EOF' > "$launcher_path"
#!/usr/bin/env bash
export WINEPREFIX="$HOME/.wine-jcid"
export QTWEBENGINE_DISABLE_SANDBOX=1
export QTWEBENGINE_CHROMIUM_FLAGS="--no-sandbox --disable-gpu-sandbox"

cd "$WINEPREFIX/drive_c/Program Files/JCI Drawing" || exit 1
exec wine "JCI Drawing.exe" "$@"
EOF
  chmod +x "$launcher_path"

  local desktop_icon="applications-engineering"
  if [[ -f "$icon_path" ]]; then
    desktop_icon="$icon_path"
  fi

  cat <<EOF > "$desktop_path"
[Desktop Entry]
Name=JCI Drawing
Comment=JCID Intelligent Drawing (esquemáticos y bitmaps)
Exec=${launcher_path}
Icon=${desktop_icon}
Terminal=false
Type=Application
Categories=Development;Electronics;Utility;
StartupNotify=true
StartupWMClass=jci drawing.exe
EOF

  if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database "${HOME}/.local/share/applications" >/dev/null 2>&1 || true
  fi
  echo "    -> JCI Drawing listo (comando: jci-drawing / menú de aplicaciones)."
}

install_battlenet() {
  if [[ "$SKIP_PACKAGES" == "true" ]]; then
    return 0
  fi

  local missing_tools=()
  local tool
  for tool in umu-run curl; do
    if ! command -v "$tool" >/dev/null 2>&1; then
      missing_tools+=("$tool")
    fi
  done
  if (( ${#missing_tools[@]} > 0 )); then
    echo "Aviso: faltan herramientas para configurar Battle.net (${missing_tools[*]})."
    return 0
  fi

  local wine_prefix="${HOME}/.wine-battlenet"
  local launcher_exe="${wine_prefix}/drive_c/Program Files (x86)/Battle.net/Battle.net Launcher.exe"
  local setup_exe="${wine_prefix}/Battle.net-Setup.exe"
  local setup_url="https://downloader.battle.net/download/getInstaller?os=win&installer=Battle.net-Setup.exe"
  local icon_dir="${HOME}/.local/share/icons/hicolor/256x256/apps"
  local icon_path="${icon_dir}/battlenet.png"
  local launcher_path="${HOME}/.local/bin/battlenet"
  local desktop_path="${HOME}/.local/share/applications/battlenet.desktop"

  echo "==> [Gaming] Preparando Battle.net (umu-launcher + Proton)..."
  mkdir -p "${wine_prefix}" "${HOME}/.local/bin" "${HOME}/.local/share/applications" "${icon_dir}"

  if [[ -f "$launcher_exe" ]]; then
    echo "    -> Battle.net ya está instalado en ${wine_prefix}; se omite descarga del instalador."
  elif [[ -f "$setup_exe" ]]; then
    echo "    -> Battle.net-Setup.exe ya está descargado en ${wine_prefix}."
  else
    local tmp_dir tmp_setup
    tmp_dir="$(mktemp -d)"
    register_cleanup_path "$tmp_dir"
    tmp_setup="${tmp_dir}/Battle.net-Setup.exe"

    echo "    -> Descargando instalador oficial Battle.net-Setup.exe..."
    if curl -fsSL -L "$setup_url" -o "$tmp_setup" && [[ -s "$tmp_setup" ]]; then
      mv -f "$tmp_setup" "$setup_exe"
      rm -rf "$tmp_dir"
    else
      echo "    Aviso: falló la descarga de Battle.net-Setup.exe (se reintentará al abrir 'battlenet')."
      rm -rf "$tmp_dir"
    fi
  fi

  # Extraer icono PNG oficial embebido en el ejecutable de Battle.net (si existe)
  local icon_src=""
  if [[ -f "$launcher_exe" ]]; then
    icon_src="$launcher_exe"
  elif [[ -f "$setup_exe" ]]; then
    icon_src="$setup_exe"
  fi
  if [[ -n "$icon_src" ]] && command -v python3 >/dev/null 2>&1; then
    python3 - "$icon_src" "$icon_path" << 'PYEOF'
import struct, sys

exe_path, png_path = sys.argv[1], sys.argv[2]
PNG_SIG = b"\x89PNG\r\n\x1a\n"
IEND_END = b"IEND\xaeB`\x82"
try:
    data = open(exe_path, "rb").read()
    pos = 0
    best = None
    while True:
        idx = data.find(PNG_SIG, pos)
        if idx == -1:
            break
        end = data.find(IEND_END, idx)
        if end == -1:
            break
        blob = data[idx : end + len(IEND_END)]
        if len(blob) >= 24 and blob[12:16] == b"IHDR":
            w, h = struct.unpack(">II", blob[16:24])
            if w == h and 32 <= w <= 512:
                if best is None or w > best[0]:
                    best = (w, blob)
        pos = end + len(IEND_END)
    if best:
        with open(png_path, "wb") as out:
            out.write(best[1])
except Exception:
    pass
PYEOF
  fi

  cat <<'EOF' > "$launcher_path"
#!/usr/bin/env bash
set -euo pipefail

export WINEPREFIX="${HOME}/.wine-battlenet"
export STORE="battlenet"
export GAMEID="umu-battlenet"
export PROTON_ENABLE_WAYLAND="${PROTON_ENABLE_WAYLAND:-0}"

if [[ -z "${PROTONPATH:-}" ]]; then
  if [[ -d /usr/share/steam/compatibilitytools.d/proton-cachyos-slr ]]; then
    export PROTONPATH="/usr/share/steam/compatibilitytools.d/proton-cachyos-slr"
  else
    export PROTONPATH="GE-Proton"
  fi
fi

if [[ -f "${HOME}/.config/kde-hypr-setup/games-drive" ]]; then
  GAMES_DRIVE="$(head -n 1 "${HOME}/.config/kde-hypr-setup/games-drive" | tr -d '\r')"
  if [[ -n "${GAMES_DRIVE}" && -d "${GAMES_DRIVE}" ]]; then
    mkdir -p "${GAMES_DRIVE}/Battle.net"
    if [[ -d "${WINEPREFIX}/dosdevices" ]]; then
      ln -sfn "${GAMES_DRIVE}/Battle.net" "${WINEPREFIX}/dosdevices/g:"
    fi
    if [[ -x "${HOME}/.local/bin/set-games-drive" && -d "${WINEPREFIX}/drive_c/users" ]]; then
      "${HOME}/.local/bin/set-games-drive" --battlenet-only "${GAMES_DRIVE}" >/dev/null 2>&1 || true
    fi
  fi
fi

LAUNCHER_EXE="${WINEPREFIX}/drive_c/Program Files (x86)/Battle.net/Battle.net Launcher.exe"
SETUP_EXE="${WINEPREFIX}/Battle.net-Setup.exe"
SETUP_URL="https://downloader.battle.net/download/getInstaller?os=win&installer=Battle.net-Setup.exe"

mkdir -p "${WINEPREFIX}"

if [[ -f "${LAUNCHER_EXE}" ]]; then
  exec umu-run "${LAUNCHER_EXE}" "$@"
fi

if [[ ! -f "${SETUP_EXE}" ]]; then
  echo "==> Descargando Battle.net-Setup.exe..."
  tmp_setup="${SETUP_EXE}.part"
  curl -fsSL -L "${SETUP_URL}" -o "${tmp_setup}"
  mv -f "${tmp_setup}" "${SETUP_EXE}"
fi

exec umu-run "${SETUP_EXE}" "$@"
EOF
  chmod +x "$launcher_path"

  local desktop_icon="applications-games"
  if [[ -f "$icon_path" ]]; then
    desktop_icon="$icon_path"
  fi

  cat <<EOF > "$desktop_path"
[Desktop Entry]
Name=Battle.net
Comment=Blizzard Battle.net (umu-launcher + Proton)
Exec=${launcher_path}
Icon=${desktop_icon}
Terminal=false
Type=Application
Categories=Game;
StartupNotify=true
StartupWMClass=battle.net.exe
EOF

  if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database "${HOME}/.local/share/applications" >/dev/null 2>&1 || true
  fi
  echo "    -> Battle.net listo (ábrelo desde el menú o con 'battlenet' para completar el asistente inicial)."
}

cleanup_duplicate_packages() {
  if [[ "$SKIP_PACKAGES" == "true" ]]; then
    return 0
  fi

  local candidates=(alacritty papirus-icon-theme tela-circle-icon-theme-nord)
  if pacman -Qq brave-bin >/dev/null 2>&1; then
    candidates+=(cachy-browser firefox)
  fi

  local found=()
  local pkg
  for pkg in "${candidates[@]}"; do
    if pacman -Qq "$pkg" >/dev/null 2>&1; then
      found+=("$pkg")
    fi
  done

  if (( ${#found[@]} == 0 )); then
    return 0
  fi

  local do_clean="$CLEAN_DUPLICATES"
  if [[ -z "$do_clean" ]]; then
    if [[ -t 0 ]]; then
      echo ""
      echo "Se han detectado paquetes duplicados/reemplazados: ${found[*]}"
      local ans=""
      read -r -p "¿Quieres desinstalarlos ahora? [s/N]: " ans || ans="n"
      case "${ans,,}" in
        s|si|sí|y|yes) do_clean="yes" ;;
        *) do_clean="no" ;;
      esac
    else
      do_clean="no"
    fi
  fi

  if [[ "$do_clean" == "yes" ]]; then
    echo "==> [Limpieza] Desinstalando paquetes duplicados: ${found[*]}..."
    for pkg in "${found[@]}"; do
      sudo pacman -Rns --noconfirm "$pkg" || true
    done
  else
    echo "==> [Limpieza] Se conservan los paquetes existentes (${found[*]})."
  fi
}

# ------------------------------------------------------------------------------
# Tema y configuración completa KDE Plasma 6 · Ronin Noir / Hyprland
# ------------------------------------------------------------------------------
install_kde_theme_and_config() {
  echo "==> [Tema 1/5] Instalando herramienta de rollback (kde-checkpoint) y guardando backup 'original'..."
  mkdir -p "${HOME}/.local/bin"
  cp -a "${FILES_DIR}/bin/kde-checkpoint" "${HOME}/.local/bin/"
  chmod +x "${HOME}/.local/bin/kde-checkpoint"

  if [[ ! -d "${HOME}/.local/share/kde-checkpoints/original" ]]; then
    "${HOME}/.local/bin/kde-checkpoint" save original
  else
    echo "    Checkpoint 'original' ya existe; se mantiene intacto."
  fi

  echo "==> [Tema 2/5] Copiando scripts, widgets Plasma 6, Krohnkite, temas, fondo y configs..."
  mkdir -p \
    "${HOME}/.local/bin" \
    "${HOME}/.local/share/applications" \
    "${HOME}/.local/share/color-schemes" \
    "${HOME}/.local/share/wallpapers" \
    "${HOME}/.local/share/plasma/plasmoids" \
    "${HOME}/.local/share/plasma/desktoptheme" \
    "${HOME}/.local/share/kwin/scripts" \
    "${HOME}/.local/share/konsole" \
    "${HOME}/.config/fish/conf.d" \
    "${HOME}/.config/kitty"

  cp -a "${FILES_DIR}/bin/kde-checkpoint" "${FILES_DIR}/bin/toggle-tiling" "${FILES_DIR}/bin/mount-disks" "${FILES_DIR}/bin/set-games-drive" "${FILES_DIR}/bin/heroic-categorize" "${FILES_DIR}/bin/heroic-launch" "${HOME}/.local/bin/"
  chmod +x "${HOME}/.local/bin/kde-checkpoint" "${HOME}/.local/bin/toggle-tiling" "${HOME}/.local/bin/mount-disks" "${HOME}/.local/bin/set-games-drive" "${HOME}/.local/bin/heroic-categorize" "${HOME}/.local/bin/heroic-launch"

  sed "s|@HOME@|${HOME}|g" "${FILES_DIR}/applications/toggle-tiling.desktop" > "${HOME}/.local/share/applications/toggle-tiling.desktop"

  cp -a "${FILES_DIR}/color-schemes/." "${HOME}/.local/share/color-schemes/"
  cp -a "${FILES_DIR}/wallpapers/." "${HOME}/.local/share/wallpapers/"
  cp -a "${FILES_DIR}/plasmoids/." "${HOME}/.local/share/plasma/plasmoids/"
  cp -a "${FILES_DIR}/desktoptheme/." "${HOME}/.local/share/plasma/desktoptheme/"
  cp -a "${FILES_DIR}/kwin-scripts/." "${HOME}/.local/share/kwin/scripts/"
  cp -a "${FILES_DIR}/konsole/." "${HOME}/.local/share/konsole/"

  cp -a "${FILES_DIR}/config/kitty/kitty.conf" "${HOME}/.config/kitty/"
  cp -a "${FILES_DIR}/config/starship.toml" "${HOME}/.config/"
  cp -a "${FILES_DIR}/config/fish/config.fish" "${HOME}/.config/fish/"
  cp -a "${FILES_DIR}/config/fish/conf.d/noctalia_theme.fish" "${HOME}/.config/fish/conf.d/"
  cp -a "${FILES_DIR}/config/konsolerc" "${HOME}/.config/"

  rm -f "${HOME}/.config/fish/functions/fish_prompt.fish" "${HOME}/.config/fish/functions/fish_right_prompt.fish"

  local wallpaper_file="ronin-crimson-peaks.jpg"

  # Generar tema de cursor unificado RoninNoir-Crimson (recolorea los 5 colores de Bibata a carmesí #d9384e)
  local cursor_theme="Bibata-Modern-Classic"
  local cursor_src=""
  for cdir in /usr/share/icons/Bibata-Modern-Classic "${HOME}/.local/share/icons/Bibata-Modern-Classic" /usr/share/icons/breeze_cursors; do
    if [[ -d "${cdir}/cursors" ]]; then
      cursor_src="$cdir"
      break
    fi
  done
  if [[ -n "$cursor_src" ]] && command -v python3 >/dev/null 2>&1; then
    echo "    Generando tema de cursor unificado RoninNoir-Crimson (carmesí #d9384e)..."
    python3 - "$cursor_src" "${HOME}/.local/share/icons/RoninNoir-Crimson" << 'PYEOF'
import os, pathlib, shutil, struct, sys

src = pathlib.Path(sys.argv[1])
dst = pathlib.Path(sys.argv[2])
if dst.exists():
    shutil.rmtree(dst)
(dst / "cursors").mkdir(parents=True, exist_ok=True)

def recolor_xcursor(data: bytes, force_crimson_fill: bool) -> bytes:
    if len(data) < 16 or data[:4] != b"Xcur":
        return data
    buf = bytearray(data)
    _, hdr_size, _, ntoc = struct.unpack_from("<4sIII", buf, 0)
    for i in range(ntoc):
        t, _, pos = struct.unpack_from("<III", buf, hdr_size + i * 12)
        if t != 0xfffd0002:
            continue
        ch_hdr, _, _, _, w, h, _, _, _ = struct.unpack_from("<IIIIIIIII", buf, pos)
        px_start = pos + ch_hdr
        px_end = px_start + w * h * 4
        for off in range(px_start, px_end, 4):
            b, g, r, a = buf[off], buf[off + 1], buf[off + 2], buf[off + 3]
            if a < 8:
                continue
            inv_a = 1.0 / a
            rf = min(1.0, r * inv_a)
            gf = min(1.0, g * inv_a)
            bf = min(1.0, b * inv_a)
            delta = max(rf, gf, bf) - min(rf, gf, bf)
            lum = 0.299 * rf + 0.587 * gf + 0.114 * bf
            if delta > 0.05:
                # Cualquier píxel de color (los 5 colores de Bibata / acentos) -> carmesí uniforme #d9384e
                shade = 0.85 + 0.22 * lum
                tr = min(255.0, 217.0 * shade)
                tg = min(255.0, 56.0 * shade)
                tb = min(255.0, 78.0 * shade)
                blend = min(1.0, (delta - 0.05) / 0.15)
                nr = rf * 255.0 * (1.0 - blend) + tr * blend
                ng = gf * 255.0 * (1.0 - blend) + tg * blend
                nb = bf * 255.0 * (1.0 - blend) + tb * blend
                af = a / 255.0
                buf[off] = int(nb * af + 0.5)
                buf[off + 1] = int(ng * af + 0.5)
                buf[off + 2] = int(nr * af + 0.5)
            elif force_crimson_fill and a >= 140 and lum < 0.65:
                # En cursores de redimensionado con relleno oscuro neutro (bordes rectos),
                # teñir también el cuerpo oscuro al mismo carmesí #d9384e preservando el borde blanco
                blend = 1.0 if lum <= 0.35 else (0.65 - lum) / 0.30
                tr, tg, tb = 217.0, 56.0, 78.0
                nr = rf * 255.0 * (1.0 - blend) + tr * blend
                ng = gf * 255.0 * (1.0 - blend) + tg * blend
                nb = bf * 255.0 * (1.0 - blend) + tb * blend
                af = a / 255.0
                buf[off] = int(nb * af + 0.5)
                buf[off + 1] = int(ng * af + 0.5)
                buf[off + 2] = int(nr * af + 0.5)
    return bytes(buf)

resize_tokens = (
    "resize", "double_arrow", "size_hor", "size_ver", "size_bdiag", "size_fdiag",
    "size_all", "_side", "_corner", "fleur", "all-scroll", "split_h", "split_v",
)
aliases = {}
for entry in (src / "cursors").iterdir():
    if entry.is_symlink():
        try:
            target = entry.resolve().name
        except Exception:
            target = os.readlink(entry)
        aliases.setdefault(target, set()).add(entry.name.lower())
    elif entry.is_file():
        aliases.setdefault(entry.name, set()).add(entry.name.lower())

for entry in (src / "cursors").iterdir():
    out = dst / "cursors" / entry.name
    if entry.is_symlink():
        os.symlink(os.readlink(entry), out)
    elif entry.is_file():
        names = aliases.get(entry.name, {entry.name.lower()})
        is_resize = any(tok in nm for nm in names for tok in resize_tokens)
        out.write_bytes(recolor_xcursor(entry.read_bytes(), is_resize))

(dst / "index.theme").write_text(
    "[Icon Theme]\n"
    "Name=RoninNoir-Crimson\n"
    "Comment=Cursor oscuro unificado con acentos carmesí Ronin Noir (#d9384e)\n"
    "Inherits=hicolor\n"
)
PYEOF
    # Instalar también en ~/.icons y /usr/share/icons ANTES de plasma-apply-cursortheme (libxcursor/Plasma 6)
    mkdir -p "${HOME}/.icons"
    ln -sfn "${HOME}/.local/share/icons/RoninNoir-Crimson" "${HOME}/.icons/RoninNoir-Crimson"
    sudo rm -rf /usr/share/icons/RoninNoir-Crimson
    sudo cp -a "${HOME}/.local/share/icons/RoninNoir-Crimson" /usr/share/icons/RoninNoir-Crimson
    sudo chown -R root:root /usr/share/icons/RoninNoir-Crimson
    sudo chmod -R a+rX /usr/share/icons/RoninNoir-Crimson
    cursor_theme="RoninNoir-Crimson"
  fi

  echo "==> [Tema 3/5] Aplicando tema visual Ronin Noir, fuentes, iconos, cursor, login y arranque..."
  plasma-apply-desktoptheme RoninNoirBar || true
  plasma-apply-colorscheme RoninNoir || true
  # Forzar recarga real de caché de cursores en KWin si RoninNoir-Crimson ya estaba activo
  if [[ "$cursor_theme" == "RoninNoir-Crimson" ]]; then
    plasma-apply-cursortheme breeze_cursors --size 24 >/dev/null 2>&1 || true
  fi
  kwriteconfig6 --file kcminputrc --group Mouse --key cursorTheme "$cursor_theme"
  kwriteconfig6 --file kcminputrc --group Mouse --key cursorSize 24
  plasma-apply-cursortheme "$cursor_theme" --size 24 || true
  plasma-apply-wallpaperimage "${HOME}/.local/share/wallpapers/${wallpaper_file}" || true

  kwriteconfig6 --file kdeglobals --group Icons --key Theme Tela-circle-dracula-dark
  kwriteconfig6 --file kdeglobals --group General --key font "Inter,10,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"
  kwriteconfig6 --file kdeglobals --group General --key fixed "JetBrainsMono Nerd Font,10,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"
  kwriteconfig6 --file kdeglobals --group General --key smallestReadableFont "Inter,8,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"
  kwriteconfig6 --file kdeglobals --group General --key toolBarFont "Inter,10,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"
  kwriteconfig6 --file kdeglobals --group General --key menuFont "Inter,10,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"
  kwriteconfig6 --file kdeglobals --group WM --key activeFont "Inter,10,-1,5,600,0,0,0,0,0,0,0,0,0,0,1"
  kwriteconfig6 --file kdeglobals --group KDE --key AnimationDurationFactor 0.75
  kwriteconfig6 --file kdeglobals --group General --key TerminalApplication kitty
  kwriteconfig6 --file kdeglobals --group General --key TerminalService kitty.desktop

  # Sincronizar tema oscuro, iconos, fuente y cursor en apps GTK3/GTK4 y Flatpak
  mkdir -p "${HOME}/.config/gtk-3.0" "${HOME}/.config/gtk-4.0"
  local gtk_cfg
  for gtk_cfg in "${HOME}/.config/gtk-3.0/settings.ini" "${HOME}/.config/gtk-4.0/settings.ini"; do
    kwriteconfig6 --file "$gtk_cfg" --group Settings --key gtk-application-prefer-dark-theme --type bool true
    kwriteconfig6 --file "$gtk_cfg" --group Settings --key gtk-icon-theme-name Tela-circle-dracula-dark
    kwriteconfig6 --file "$gtk_cfg" --group Settings --key gtk-cursor-theme-name "$cursor_theme"
    kwriteconfig6 --file "$gtk_cfg" --group Settings --key gtk-cursor-theme-size 24
    kwriteconfig6 --file "$gtk_cfg" --group Settings --key gtk-font-name "Inter 10"
  done
  if command -v gsettings >/dev/null 2>&1; then
    gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark' >/dev/null 2>&1 || true
    gsettings set org.gnome.desktop.interface icon-theme 'Tela-circle-dracula-dark' >/dev/null 2>&1 || true
    gsettings set org.gnome.desktop.interface cursor-theme "$cursor_theme" >/dev/null 2>&1 || true
    gsettings set org.gnome.desktop.interface cursor-size 24 >/dev/null 2>&1 || true
  fi
  if command -v flatpak >/dev/null 2>&1; then
    flatpak override --user \
      --filesystem=xdg-data/icons:ro \
      --filesystem="${HOME}/.icons:ro" \
      --filesystem=xdg-config/gtk-3.0:ro \
      --filesystem=xdg-config/gtk-4.0:ro \
      --env="XCURSOR_THEME=${cursor_theme}" \
      --env=XCURSOR_SIZE=24 >/dev/null 2>&1 || true
  fi

  # Fondo en pantalla de bloqueo y ocultar controles de reproducción (privacidad)
  kwriteconfig6 --file kscreenlockerrc --group Greeter --key WallpaperPlugin org.kde.image
  kwriteconfig6 --file kscreenlockerrc --group Greeter --group Wallpaper --group org.kde.image --group General --key Image "file://${HOME}/.local/share/wallpapers/${wallpaper_file}"
  kwriteconfig6 --file kscreenlockerrc --group Greeter --group LnF --group General --key showMediaControls --type bool false

  # Sincronizar pantalla de login (Plasma Login Manager) con Ronin Noir y el mismo fondo
  if id plasmalogin >/dev/null 2>&1 || [[ -f /etc/plasmalogin.conf ]]; then
    echo "    Aplicando fondo y tema Ronin Noir a la pantalla de login (plasmalogin)..."
    if [[ -f /etc/plasmalogin.conf && ! -f /etc/plasmalogin.conf.bak-original ]]; then
      sudo cp -f /etc/plasmalogin.conf /etc/plasmalogin.conf.bak-original
    fi
    sudo install -Dm644 "${HOME}/.local/share/wallpapers/${wallpaper_file}" "/usr/share/wallpapers/${wallpaper_file}"
    sudo install -Dm644 "${HOME}/.local/share/color-schemes/RoninNoir.colors" /usr/share/color-schemes/RoninNoir.colors
    sudo kwriteconfig6 --file /etc/plasmalogin.conf --group Greeter --key WallpaperPluginId org.kde.image
    sudo kwriteconfig6 --file /etc/plasmalogin.conf --group Greeter --group Wallpaper --group org.kde.image --group General --key Image "file:///usr/share/wallpapers/${wallpaper_file}"
    if id plasmalogin >/dev/null 2>&1; then
      local pl_home
      pl_home="$(getent passwd plasmalogin | cut -d: -f6)"
      if [[ -n "$pl_home" && "$pl_home" != "/" ]]; then
        sudo install -d -o plasmalogin -g plasmalogin "${pl_home}/.config"
        sudo cp -f "${HOME}/.config/kdeglobals" "${pl_home}/.config/kdeglobals"
        [[ -f "${HOME}/.config/kcminputrc" ]] && sudo cp -f "${HOME}/.config/kcminputrc" "${pl_home}/.config/kcminputrc"
        sudo kwriteconfig6 --file "${pl_home}/.config/plasmarc" --group Theme --key name default
        sudo chown -R plasmalogin:plasmalogin "${pl_home}/.config"
      fi
    fi
  fi

  # Aplicar tema Ronin Noir a pantalla completa y arranque silencioso en Limine
  # Nota: en CachyOS/Arch /boot suele montarse con umask=0077 (solo accesible con sudo)
  local esp_root=""
  local limine_conf=""
  local esp_from_default=""
  if [[ -r /etc/default/limine ]]; then
    esp_from_default="$(sed -n 's/^[[:space:]]*ESP_PATH[[:space:]]*=[[:space:]]*//p' /etc/default/limine | head -n 1 | sed 's/[[:space:]]*#.*$//; s/^["'\'']//; s/["'\'']$//')"
  fi

  local search_roots=()
  [[ -n "$esp_from_default" ]] && search_roots+=("${esp_from_default%/}")
  search_roots+=(/boot /efi /boot/efi)

  local root_dir candidate
  for root_dir in "${search_roots[@]}"; do
    for candidate in "${root_dir}/limine.conf" "${root_dir}/EFI/limine/limine.conf" "${root_dir}/limine/limine.conf"; do
      if sudo test -f "$candidate"; then
        limine_conf="$candidate"
        esp_root="$root_dir"
        break 2
      fi
    done
  done

  if [[ -n "$limine_conf" ]]; then
    echo "    Configurando arranque silencioso (sin texto de consola) y fondo Ronin Noir en Limine (${limine_conf})..."
    if ! sudo test -f "${limine_conf}.bak-original"; then
      sudo cp -f "$limine_conf" "${limine_conf}.bak-original"
    fi

    # Silenciar mensajes de consola del kernel/udev/systemd (mantiene errores críticos con show_status=auto)
    if [[ -f /etc/default/limine ]]; then
      if [[ ! -f /etc/default/limine.bak-original ]]; then
        sudo cp -f /etc/default/limine /etc/default/limine.bak-original
      fi
      local limine_default_changed=""
      limine_default_changed="$(sudo python3 - << 'PYEOF'
import pathlib, re

p = pathlib.Path("/etc/default/limine")
text = p.read_text()
active_text = "\n".join(line.split("#", 1)[0] for line in text.splitlines())
silent_flags = [
    "quiet",
    "splash",
    "loglevel=3",
    "rd.udev.log_level=3",
    "rd.systemd.show_status=auto",
    "vt.global_cursor_default=0",
]
missing = [f for f in silent_flags if re.search(rf'(^|[\s"\']){re.escape(f)}($|[\s"\'])', active_text, re.M) is None]
if missing:
    line = f'KERNEL_CMDLINE[default]+=" {" ".join(missing)}"\n'
    if text and not text.endswith("\n"):
        text += "\n"
    p.write_text(text + "# Arranque silencioso (kde-hypr-setup)\n" + line)
    print("UPDATED")
PYEOF
      )"
      if [[ "$limine_default_changed" == "UPDATED" ]] && command -v limine-update >/dev/null 2>&1; then
        sudo limine-update >/dev/null 2>&1 || true
      fi
    fi

    printf 'kernel.printk = 3 3 3 3\n' | sudo tee /etc/sysctl.d/20-quiet-printk.conf >/dev/null

    sudo cp -f "${HOME}/.local/share/wallpapers/${wallpaper_file}" "${esp_root}/${wallpaper_file}"
    if [[ "$wallpaper_file" != "ronin-moon-torii.jpg" ]]; then
      sudo rm -f "${esp_root}/ronin-moon-torii.jpg"
    fi
    sudo python3 - "$limine_conf" "$wallpaper_file" << 'PYEOF'
import pathlib, sys

conf = pathlib.Path(sys.argv[1])
wallpaper_name = sys.argv[2]
lines = conf.read_text().splitlines(keepends=True)
split_idx = next(
    (
        i for i, l in enumerate(lines)
        if l.lstrip().startswith("/") or l.lstrip().startswith("comment: machine-id=")
    ),
    len(lines),
)
header_lines, entries_lines = lines[:split_idx], lines[split_idx:]

style_prefixes = (
    "wallpaper:", "wallpaper_style:", "backdrop:",
    "interface_branding:", "interface_branding_color:", "interface_branding_colour:",
    "interface_help_hidden:",
    "interface_help_color:", "interface_help_colour:",
    "interface_help_color_bright:", "interface_help_colour_bright:",
    "terse:", "verbose:",
    "term_background:", "term_foreground:",
    "term_background_bright:", "term_foreground_bright:",
    "term_palette:", "term_palette_bright:",
    "term_margin:", "term_margin_gradient:",
)
comment_prefixes = (
    "# Ronin Noir",
    "# CachyOS Limine theme",
    "# Author: diegons490",
)
kept = [
    l for l in header_lines
    if not any(l.strip().startswith(c) for c in comment_prefixes)
    and not any(l.strip().startswith(p) for p in style_prefixes)
]
while kept and kept[-1].strip() == "":
    kept.pop()

# Nota Limine: en term_background (TTRRGGBB), TT=ff es 100% transparente (fondo a pantalla completa sin caja oscura)
ronin_block = f"""# Ronin Noir · Tema visual Limine (pantalla completa + arranque limpio)
terse: yes
verbose: no
interface_help_hidden: yes
interface_help_color: 9a9aa6
interface_help_color_bright: e8586b
interface_branding:
wallpaper: boot():/{wallpaper_name}
wallpaper_style: stretched
backdrop: 141418
term_background: ffffffff
term_foreground: e6e6eb
term_background_bright: d9384e
term_foreground_bright: fafafa
term_palette: 141418;d9384e;9ece9e;e8c28a;9aa8c7;e8586b;94b8b8;d4d4df
term_palette_bright: 5c5c6b;ff6b7f;b5e0b5;f5d4a0;b4c2e0;f07185;b0d4d4;fafafa
term_margin: 64
term_margin_gradient: 0

"""
tmp = conf.with_suffix(".conf.tmp")
tmp.write_text("".join(kept) + ("\n" if kept else "") + ronin_block + "".join(entries_lines))
tmp.replace(conf)
PYEOF
    if grep -qE '^[[:space:]]*ENABLE_ENROLL_LIMINE_CONFIG=["'\'']?yes["'\'']?([[:space:]]|#|$)' /etc/default/limine 2>/dev/null && command -v limine-enroll-config >/dev/null 2>&1; then
      sudo limine-enroll-config || true
    fi
  else
    echo "    Aviso: no se encontró limine.conf en /boot, /efi ni /boot/efi; se omite tema Limine."
  fi

  # KRunner flotante
  kwriteconfig6 --file krunnerrc --group General --key FreeFloating true
  kwriteconfig6 --file krunnerrc --group Plugins --key baloosearchEnabled false

  # Dolphin: abrir siempre en Home al iniciar (sin restaurar carpetas/pestañas al cerrar)
  kwriteconfig6 --file dolphinrc --group General --key RememberOpenedTabs --type bool false
  kwriteconfig6 --file dolphinrc --group General --key HomeUrl "${HOME}"
  kwriteconfig6 --file dolphinrc --group General --key ModifiedStartupSettings --type bool true

  echo "==> [Tema 4/5] Configurando KWin, Breeze minimalista, 4 escritorios, Krohnkite y barra..."
  kwriteconfig6 --file breezerc --group Common --key OutlineCloseButton false
  kwriteconfig6 --file breezerc --group Common --key ShadowSize ShadowSmall
  kwriteconfig6 --file breezerc --group Common --key ShadowStrength 110
  kwriteconfig6 --file breezerc --group Common --key ShadowColor "10,10,16"
  kwriteconfig6 --file breezerc --group Windeco --key DrawBackgroundGradient false
  kwriteconfig6 --file breezerc --group Windeco --key DrawBorderOnMaximizedWindows false
  kwriteconfig6 --file breezerc --group Windeco --key DrawTitleBarSeparator false
  kwriteconfig6 --file breezerc --group Windeco --key TitleAlignment AlignCenter
  kwriteconfig6 --file breezerc --group Windeco --key ButtonSize ButtonSmall
  kwriteconfig6 --file breezerc --group Windeco --key AnimationsEnabled true
  kwriteconfig6 --file breezerc --group Windeco --key AnimationsDuration 120

  kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key library org.kde.breeze
  kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key theme Breeze
  kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key BorderSize None
  kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key BorderSizeAuto false
  kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key ButtonsOnLeft ""
  kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key ButtonsOnRight "IAX"

  kwriteconfig6 --file kwinrc --group Windows --key Placement Centered
  kwriteconfig6 --file kwinrc --group Windows --key FocusPolicy FocusFollowsMouse
  kwriteconfig6 --file kwinrc --group Windows --key AutoRaise false
  kwriteconfig6 --file kwinrc --group Windows --key DelayFocusInterval 50
  kwriteconfig6 --file kwinrc --group Windows --key NextFocusPrefersMouse true
  kwriteconfig6 --file kwinrc --group Windows --key PerOutputVirtualDesktops true

  kwriteconfig6 --file kwinrc --group Desktops --key NavigationWrapsAround true

  local has_kwin_session=false
  if command -v qdbus6 >/dev/null 2>&1 && qdbus6 org.kde.KWin /KWin >/dev/null 2>&1; then
    has_kwin_session=true
  fi

  if [[ "$has_kwin_session" == "true" ]]; then
    local current_desktops pos num desktop_id
    current_desktops="$(qdbus6 org.kde.KWin /VirtualDesktopManager org.kde.KWin.VirtualDesktopManager.count 2>/dev/null || echo 1)"
    if [[ ! "$current_desktops" =~ ^[0-9]+$ ]]; then
      current_desktops=1
    fi
    for pos in 1 2 3; do
      num=$((pos + 1))
      if (( current_desktops < num )); then
        qdbus6 org.kde.KWin /VirtualDesktopManager org.kde.KWin.VirtualDesktopManager.createDesktop "$pos" "$num" >/dev/null 2>&1 || true
        current_desktops="$num"
      fi
    done
    for num in 1 2 3 4; do
      desktop_id="$(kreadconfig6 --file kwinrc --group Desktops --key "Id_${num}" 2>/dev/null || true)"
      if [[ -n "$desktop_id" ]]; then
        qdbus6 org.kde.KWin /VirtualDesktopManager org.kde.KWin.VirtualDesktopManager.setDesktopName "$desktop_id" "$num" >/dev/null 2>&1 || true
      fi
    done
    gdbus call --session --dest org.kde.KWin --object-path /VirtualDesktopManager \
      --method org.freedesktop.DBus.Properties.Set org.kde.KWin.VirtualDesktopManager rows '<uint32 1>' >/dev/null 2>&1 || true
    gdbus call --session --dest org.kde.KWin --object-path /VirtualDesktopManager \
      --method org.freedesktop.DBus.Properties.Set org.kde.KWin.VirtualDesktopManager navigationWrappingAround '<true>' >/dev/null 2>&1 || true
  else
    kwriteconfig6 --file kwinrc --group Desktops --key Number 4
    kwriteconfig6 --file kwinrc --group Desktops --key Rows 1
  fi

  kwriteconfig6 --file kwinrc --group Plugins --key contrastEnabled true
  kwriteconfig6 --file kwinrc --group Plugins --key slideEnabled true
  kwriteconfig6 --file kwinrc --group Plugins --key scaleEnabled true
  kwriteconfig6 --file kwinrc --group Plugins --key overviewEnabled true
  kwriteconfig6 --file kwinrc --group Tiling --key padding 10

  # Desactivar esquinas activas (hot corners) para que no salte la Vista general al rozar con el ratón
  kwriteconfig6 --file kwinrc --group Effect-overview --key BorderActivate 9
  kwriteconfig6 --file kwinrc --group Effect-windowview --key BorderActivate 9
  kwriteconfig6 --file kwinrc --group Effect-windowview --key BorderActivateAll 9
  kwriteconfig6 --file kwinrc --group Effect-windowview --key BorderActivateClass 9
  kwriteconfig6 --file kwinrc --group ElectricBorders --key TopLeft None
  kwriteconfig6 --file kwinrc --group ElectricBorders --key TopRight None
  kwriteconfig6 --file kwinrc --group ElectricBorders --key BottomLeft None
  kwriteconfig6 --file kwinrc --group ElectricBorders --key BottomRight None

  # Better Blur DX (si quedó instalado); si no, mantener blur nativo de KWin
  if pacman -Qq kwin-effects-better-blur-dx >/dev/null 2>&1; then
    echo "    Configurando Better Blur DX (desenfoque forzado en Kitty/Dolphin/Konsole)..."
    kwriteconfig6 --file kwinrc --group Plugins --key blurEnabled false
    kwriteconfig6 --file kwinrc --group Plugins --key better_blur_dxEnabled true
    kwriteconfig6 --file kwinrc --group Effect-better-blur-dx --key BlurStrength 6
    kwriteconfig6 --file kwinrc --group Effect-better-blur-dx --key NoiseStrength 0
    kwriteconfig6 --file kwinrc --group Effect-better-blur-dx --key CornerRadius 10
    kwriteconfig6 --file kwinrc --group Effect-better-blur-dx --key BlurDecorations true
    kwriteconfig6 --file kwinrc --group Effect-better-blur-dx --key BlurDocks false
    kwriteconfig6 --file kwinrc --group Effect-better-blur-dx --key BlurMatching true
    kwriteconfig6 --file kwinrc --group Effect-better-blur-dx --key BlurNonMatching false
    kwriteconfig6 --file kwinrc --group Effect-better-blur-dx --key WindowClasses $'kitty\norg.kde.dolphin\norg.kde.konsole'
  else
    kwriteconfig6 --file kwinrc --group Plugins --key blurEnabled true
    kwriteconfig6 --file kwinrc --group Effect-blur --key BlurStrength 5
    kwriteconfig6 --file kwinrc --group Effect-blur --key NoiseStrength 0
  fi

  # KDE Rounded Corners: esquinas redondeadas 10px + borde activo carmesí estilo Hyprland
  if pacman -Qq kwin-effect-rounded-corners >/dev/null 2>&1; then
    echo "    Configurando KDE Rounded Corners (esquinas 10px + borde activo carmesí)..."
    kwriteconfig6 --file kwinrc --group Plugins --key kwin4_effect_shapecornersEnabled true
    kwriteconfig6 --file kwinrc --group Round-Corners --key Size 10
    kwriteconfig6 --file kwinrc --group Round-Corners --key InactiveCornerRadius 10
    kwriteconfig6 --file kwinrc --group Round-Corners --key AnimationDuration 0
    kwriteconfig6 --file kwinrc --group Round-Corners --key ShadowSize 0
    kwriteconfig6 --file kwinrc --group Round-Corners --key InactiveShadowSize 0
    kwriteconfig6 --file kwinrc --group Round-Corners --key OutlineThickness 2.5
    kwriteconfig6 --file kwinrc --group Round-Corners --key InactiveOutlineThickness 1
    kwriteconfig6 --file kwinrc --group Round-Corners --key ActiveOutlineUseCustom true
    kwriteconfig6 --file kwinrc --group Round-Corners --key ActiveOutlineUsePalette false
    kwriteconfig6 --file kwinrc --group Round-Corners --key OutlineColor "217,56,78"
    kwriteconfig6 --file kwinrc --group Round-Corners --key ActiveOutlineAlpha 255
    kwriteconfig6 --file kwinrc --group Round-Corners --key InactiveOutlineUseCustom true
    kwriteconfig6 --file kwinrc --group Round-Corners --key InactiveOutlineUsePalette false
    kwriteconfig6 --file kwinrc --group Round-Corners --key InactiveOutlineColor "52,52,63"
    kwriteconfig6 --file kwinrc --group Round-Corners --key InactiveOutlineAlpha 160
    kwriteconfig6 --file kwinrc --group Round-Corners --key DisableRoundTile false
    kwriteconfig6 --file kwinrc --group Round-Corners --key DisableOutlineTile false
    kwriteconfig6 --file kwinrc --group Round-Corners --key DisableRoundFullScreen true
    kwriteconfig6 --file kwinrc --group Round-Corners --key DisableOutlineFullScreen true
  fi

  kwriteconfig6 --file kwinrc --group Script-krohnkite --key noTileBorder true
  kwriteconfig6 --file kwinrc --group Script-krohnkite --key screenGapLeft 12
  kwriteconfig6 --file kwinrc --group Script-krohnkite --key screenGapRight 12
  kwriteconfig6 --file kwinrc --group Script-krohnkite --key screenGapTop 12
  kwriteconfig6 --file kwinrc --group Script-krohnkite --key screenGapBottom 12
  kwriteconfig6 --file kwinrc --group Script-krohnkite --key screenGapBetween 12
  kwriteconfig6 --file kwinrc --group Script-krohnkite --key floatUtility true
  kwriteconfig6 --file kwinrc --group Script-krohnkite --key adjustLayout true
  kwriteconfig6 --file kwinrc --group Script-krohnkite --key adjustLayoutLive true
  kwriteconfig6 --file kwinrc --group Script-krohnkite --key preventProtrusion true
  kwriteconfig6 --file kwinrc --group Script-krohnkite --key monocleMaximize true
  kwriteconfig6 --file kwinrc --group Script-krohnkite --key ignoreClass "krunner,yakuake,spectacle,kded5,xwaylandvideobridge,plasmashell,ksplashqml,org.kde.plasmashell,org.kde.polkit-kde-authentication-agent-1,org.kde.kruler,kruler,kwin_wayland,ksmserver-logout-greeter,awakened-poe-trade,exiled-exchange-2"
  kwriteconfig6 --file kwinrc --group Plugins --key krohnkiteEnabled true

  kbuildsycoca6 --noincremental >/dev/null 2>&1 || true

  if [[ "$has_kwin_session" == "true" ]]; then
    qdbus6 org.kde.KWin /Scripting org.kde.kwin.Scripting.unloadScript "krohnkite" >/dev/null 2>&1 || true
    qdbus6 org.kde.KWin /KWin reconfigure >/dev/null 2>&1 || true
    qdbus6 org.kde.KWin /Scripting org.kde.kwin.Scripting.start >/dev/null 2>&1 || true
    sleep 1

    # Cargar explícitamente los efectos KWin recién instalados (y recompilar desde AUR si hay desfase de ABI)
    if pacman -Qq kwin-effects-better-blur-dx >/dev/null 2>&1; then
      local bb_loaded
      bb_loaded="$(qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.loadEffect better_blur_dx 2>/dev/null || echo false)"
      if [[ "$bb_loaded" != "true" && "$SKIP_PACKAGES" == "false" ]]; then
        echo "    Aviso: kwin-effects-better-blur-dx tiene desfase de ABI con tu KWin actual; recompilando desde AUR..."
        if rebuild_aur_package kwin-effects-better-blur-dx; then
          qdbus6 org.kde.KWin /KWin reconfigure >/dev/null 2>&1 || true
          sleep 1
          bb_loaded="$(qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.loadEffect better_blur_dx 2>/dev/null || echo false)"
        fi
      fi
      if [[ "$bb_loaded" == "true" ]]; then
        qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.reconfigureEffect better_blur_dx >/dev/null 2>&1 || true
      else
        echo "    Aviso: Better Blur DX no pudo cargarse; activando blur nativo de KWin como respaldo."
        kwriteconfig6 --file kwinrc --group Plugins --key better_blur_dxEnabled false
        kwriteconfig6 --file kwinrc --group Plugins --key blurEnabled true
        qdbus6 org.kde.KWin /KWin reconfigure >/dev/null 2>&1 || true
      fi
    fi
    if pacman -Qq kwin-effect-rounded-corners >/dev/null 2>&1; then
      local rc_loaded
      rc_loaded="$(qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.loadEffect kwin4_effect_shapecorners 2>/dev/null || echo false)"
      if [[ "$rc_loaded" != "true" && "$SKIP_PACKAGES" == "false" ]]; then
        echo "    Aviso: kwin-effect-rounded-corners del repo tiene desfase de ABI con tu KWin actual; recompilando desde AUR..."
        if rebuild_aur_package kwin-effect-rounded-corners; then
          qdbus6 org.kde.KWin /KWin reconfigure >/dev/null 2>&1 || true
          sleep 1
          qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.loadEffect kwin4_effect_shapecorners >/dev/null 2>&1 || true
        fi
      fi
      qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.reconfigureEffect kwin4_effect_shapecorners >/dev/null 2>&1 || true
    fi
  fi

  local has_battery=false
  if compgen -G "/sys/class/power_supply/BAT*" >/dev/null 2>&1 || \
     (command -v upower >/dev/null 2>&1 && upower -e 2>/dev/null | grep -qi "battery"); then
    has_battery=true
    echo "    Batería detectada: se añadirá la píldora de batería y perfiles de energía."
  else
    echo "    Sin batería detectada: se omite la píldora de batería en la barra."
  fi

  local has_plasma_session=false
  if command -v qdbus6 >/dev/null 2>&1 && qdbus6 org.kde.plasmashell /PlasmaShell >/dev/null 2>&1; then
    has_plasma_session=true
  else
    echo "    Aviso: no se detecta una sesión activa de KDE Plasma (org.kde.plasmashell no responde en D-Bus)."
    echo "           Los archivos se han copiado, pero la barra y los atajos en vivo requieren ejecutar:"
    echo "           ./install.sh --theme-only --skip-packages dentro de una sesión gráfica de Plasma."
  fi

  local panel_js
  panel_js="$(mktemp /tmp/kde_hypr_install_panel.XXXXXX.js)"
  register_cleanup_path "$panel_js"
  printf 'var hasBattery = %s;\n' "$has_battery" > "$panel_js"
  cat << 'EOF' >> "$panel_js"
var allPanels = panels();
for (var i = 0; i < allPanels.length; i++) {
    allPanels[i].remove();
}

var topBar = new Panel();
topBar.location = "top";
topBar.height = 40;
try { topBar.floating = false; } catch(e) {}
try { topBar.alignment = "center"; } catch(e) {}
try { topBar.lengthMode = "fill"; } catch(e) {}
try { topBar.hiding = "none"; } catch(e) {}
try { topBar.opacity = "translucent"; } catch(e) {}

function addGap(px) {
    var sp = topBar.addWidget("org.kde.plasma.panelspacer");
    sp.currentConfigGroup = ["General"];
    sp.writeConfig("expanding", false);
    sp.writeConfig("length", px);
    return sp;
}

function addFlexSpacer() {
    var sp = topBar.addWidget("org.kde.plasma.panelspacer");
    sp.currentConfigGroup = ["General"];
    sp.writeConfig("expanding", true);
    return sp;
}

addGap(8);
topBar.addWidget("org.noctalia.hyprworkspaces");
addGap(8);
topBar.addWidget("org.noctalia.hyprhw");
topBar.addWidget("org.noctalia.hyprmedia");

addFlexSpacer();
topBar.addWidget("org.noctalia.hyprweather");
addGap(8);
topBar.addWidget("org.noctalia.hyprclock");
addFlexSpacer();

if (hasBattery) {
    topBar.addWidget("org.noctalia.hyprbattery");
    addGap(8);
}
topBar.addWidget("org.noctalia.hypraudio");
addGap(15);
var tray = topBar.addWidget("org.kde.plasma.systemtray");
tray.currentConfigGroup = ["General"];
tray.writeConfig("hiddenItems", "org.kde.plasma.clipboard,org.kde.plasma.keyboardindicator,org.kde.plasma.devicenotifier,org.kde.plasma.mediacontroller");
tray.writeConfig("shownItems", "org.noctalia.hyprcapslock");
addGap(15);
topBar.addWidget("org.noctalia.shortcuts");
addGap(8);
EOF

  if [[ "$has_plasma_session" == "true" ]]; then
    qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "$(cat "$panel_js")" >/dev/null 2>&1 || true
  fi
  rm -f "$panel_js"

  echo "==> [Tema 5/5] Registrando atajos de teclado estilo Hyprland en vivo..."
  local has_globalaccel=false
  if command -v gdbus >/dev/null 2>&1 && gdbus introspect --session --dest org.kde.kglobalaccel --object-path /kglobalaccel >/dev/null 2>&1; then
    has_globalaccel=true
  fi

  if [[ "$has_globalaccel" == "false" ]]; then
    echo "    Aviso: org.kde.kglobalaccel no responde en D-Bus; se omite el registro de atajos en vivo."
    echo "           Ejecuta './install.sh --theme-only --skip-packages' dentro de una sesión gráfica de Plasma."
  else
  set_foreign() {
    gdbus call --session --dest org.kde.kglobalaccel --object-path /kglobalaccel \
      --method org.kde.KGlobalAccel.setForeignShortcut "$1" "$2" >/dev/null 2>&1 || true
  }

  register_desktop_shortcut() {
    local desktop="$1" name="$2" keys="$3"
    gdbus call --session --dest org.kde.kglobalaccel --object-path /kglobalaccel \
      --method org.kde.KGlobalAccel.doRegister "['$desktop', '_launch', '$name', '$name']" >/dev/null 2>&1 || true
    gdbus call --session --dest org.kde.kglobalaccel --object-path /kglobalaccel \
      --method org.kde.KGlobalAccel.setShortcut "['$desktop', '_launch', '$name', '$name']" "$keys" 2 >/dev/null 2>&1 || true
    set_foreign "['$desktop', '_launch', '$name', '$name']" "$keys"
  }

  local i dir key
  for i in 1 2 3 4; do
    set_foreign "['plasmashell', 'activate task manager entry $i', 'plasmashell', 'Activar entrada $i']" "@ai []"
  done
  set_foreign "['org.kde.konsole.desktop', '_launch', 'Konsole', 'Konsole']" "@ai []"
  set_foreign "['systemsettings.desktop', '_launch', 'System Settings', 'System Settings']" "@ai []"
  set_foreign "['org.kde.spectacle.desktop', 'RecordRegion', 'Spectacle', 'RecordRegion']" "@ai []"
  set_foreign "['ksmserver', 'Lock Session', 'ksmserver', 'Bloquear sesión']" "[201326668]"
  set_foreign "['plasmashell', 'show-on-mouse-pos', 'plasmashell', 'Portapapeles']" "@ai []"
  set_foreign "['plasmashell', 'manage activities', 'plasmashell', 'manage activities']" "@ai []"
  set_foreign "['org_kde_powerdevil', 'powerProfile', 'Gestión de energía', 'Cambiar perfil']" "[16777470]"
  for dir in Left Right Up Down; do
    set_foreign "['kwin', 'Switch Window $dir', 'KWin', 'Switch Window $dir']" "@ai []"
  done
  # Acoplado rápido de KWin (izquierda/derecha/arriba/abajo) en Meta+Alt+Flechas mientras el tiling está activo
  set_foreign "['kwin', 'Window Quick Tile Left', 'KWin', 'Window Quick Tile Left']" "[419430418]"
  set_foreign "['kwin', 'Window Quick Tile Right', 'KWin', 'Window Quick Tile Right']" "[419430420]"
  set_foreign "['kwin', 'Window Quick Tile Top', 'KWin', 'Window Quick Tile Top']" "[419430419]"
  set_foreign "['kwin', 'Window Quick Tile Bottom', 'KWin', 'Window Quick Tile Bottom']" "[419430421]"
  for dir in Left Right; do
    set_foreign "['kwin', 'Switch One Desktop to the $dir', 'KWin', 'Switch One Desktop to the $dir']" "@ai []"
  done
  for dir in Up Down; do
    set_foreign "['kwin', 'Switch One Desktop $dir', 'KWin', 'Switch One Desktop $dir']" "@ai []"
  done
  set_foreign "['kwin', 'Window to Previous Screen', 'KWin', 'Window to Previous Screen']" "@ai []"
  # Multimonitor: saltar foco (Meta+O) y enviar ventana a otro monitor (Meta+Shift+O / Meta+Shift+Alt+Flechas)
  set_foreign "['kwin', 'Switch to Next Screen', 'KWin', 'Switch to Next Screen']" "[268435535]"
  set_foreign "['kwin', 'Window to Next Screen', 'KWin', 'Window to Next Screen']" "[301989967]"
  set_foreign "['kwin', 'Window One Screen to the Left', 'KWin', 'Window One Screen to the Left']" "[452984850]"
  set_foreign "['kwin', 'Window One Screen to the Right', 'KWin', 'Window One Screen to the Right']" "[452984852]"
  set_foreign "['kwin', 'Window One Screen Up', 'KWin', 'Window One Screen Up']" "[452984851]"
  set_foreign "['kwin', 'Window One Screen Down', 'KWin', 'Window One Screen Down']" "[452984853]"
  set_foreign "['kwin', 'Show Desktop', 'KWin', 'Show Desktop']" "@ai []"
  set_foreign "['kwin', 'Edit Tiles', 'KWin', 'Editar mosaicos']" "@ai []"

  # Krohnkite (Meta+Shift+T para Tile Layout; Meta+T queda libre para activar/desactivar Tiling)
  set_foreign "['kwin', 'KrohnkiteTileLayout', 'KWin', 'Krohnkite: Tile Layout']" "[301989972]"
  set_foreign "['kwin', 'KrohnkiteSetMaster', 'KWin', 'Krohnkite: Set master']" "[318767108]"
  set_foreign "['kwin', 'KrohnkiteIncrease', 'KWin', 'Krohnkite: Increase']" "[268435529]"
  set_foreign "['kwin', 'KrohnkiteDecrease', 'KWin', 'Krohnkite: Decrease']" "[268435524]"
  set_foreign "['kwin', 'KrohnkiteRotatePart', 'KWin', 'Krohnkite: Rotate Part']" "@ai []"
  set_foreign "['kwin', 'KrohnkiteRotate', 'KWin', 'Krohnkite: Rotate']" "[301989970]"
  set_foreign "['kwin', 'KrohnkiteMonocleLayout', 'KWin', 'Krohnkite: Monocle Layout']" "[301989965]"
  set_foreign "['kwin', 'KrohnkiteToggleFloat', 'KWin', 'Krohnkite: Toggle Float']" "[268435542]"
  set_foreign "['kwin', 'KrohnkiteFloatAll', 'KWin', 'Krohnkite: Toggle Float All']" "[301989974]"

  # Foco y movimiento (Flechas + HJKL)
  set_foreign "['kwin', 'KrohnkiteFocusLeft', 'KWin', 'Krohnkite: Focus Left']" "[285212690, 268435528]"
  set_foreign "['kwin', 'KrohnkiteFocusDown', 'KWin', 'Krohnkite: Focus Down']" "[285212693, 268435530]"
  set_foreign "['kwin', 'KrohnkiteFocusUp', 'KWin', 'Krohnkite: Focus Up']" "[285212691, 268435531]"
  set_foreign "['kwin', 'KrohnkiteFocusRight', 'KWin', 'Krohnkite: Focus Right']" "[285212692, 268435532]"
  set_foreign "['kwin', 'KrohnkiteShiftLeft', 'KWin', 'Krohnkite: Move Left']" "[318767122, 301989960]"
  set_foreign "['kwin', 'KrohnkiteShiftDown', 'KWin', 'Krohnkite: Move Down/Next']" "[318767125, 301989962]"
  set_foreign "['kwin', 'KrohnkiteShiftUp', 'KWin', 'Krohnkite: Move Up/Prev']" "[318767123, 301989963]"
  set_foreign "['kwin', 'KrohnkiteShiftRight', 'KWin', 'Krohnkite: Move Right']" "[318767124, 301989964]"

  # Redimensionar ventana en tiling (Meta+Ctrl+Flechas y Meta+Ctrl+HJKL)
  set_foreign "['kwin', 'KrohnkiteShrinkWidth', 'KWin', 'Krohnkite: Shrink Width']" "[352321554, 335544392]"
  set_foreign "['kwin', 'KrohnkiteGrowHeight', 'KWin', 'Krohnkite: Grow Height']" "[352321557, 335544394]"
  set_foreign "['kwin', 'KrohnkiteShrinkHeight', 'KWin', 'Krohnkite: Shrink Height']" "[352321555, 335544395]"
  set_foreign "['kwin', 'KrohnkitegrowWidth', 'KWin', 'Krohnkite: Grow Width']" "[352321556, 335544396]"

  # Ventanas (Meta+Q, Meta+C, Alt+F4)
  set_foreign "['kwin', 'Window Close', 'KWin', 'Cerrar la ventana']" "[268435537, 268435523, 150994995]"
  set_foreign "['kwin', 'Window Fullscreen', 'KWin', 'Ventana en pantalla completa']" "@ai []"
  set_foreign "['kwin', 'Window Maximize', 'KWin', 'Maximizar la ventana']" "[268435526, 285212694]"
  set_foreign "['kwin', 'Window Fullscreen', 'KWin', 'Ventana en pantalla completa']" "[301989958]"
  set_foreign "['kwin', 'Window Minimize', 'KWin', 'Minimizar la ventana']" "[268435533, 285212695]"

  # Escritorios virtuales 1..4 (US International + Meta+Ctrl+1..4)
  for i in 1 2 3 4; do
    key=$((268435504 + i))
    set_foreign "['kwin', 'Switch to Desktop $i', 'KWin', 'Cambiar al escritorio $i']" "[$key]"
  done
  set_foreign "['kwin', 'Window to Desktop 1', 'KWin', 'Ventana al escritorio 1']" "[268435489, 335544369]"
  set_foreign "['kwin', 'Window to Desktop 2', 'KWin', 'Ventana al escritorio 2']" "[268435520, 335544370]"
  set_foreign "['kwin', 'Window to Desktop 3', 'KWin', 'Ventana al escritorio 3']" "[268435491, 335544371]"
  set_foreign "['kwin', 'Window to Desktop 4', 'KWin', 'Ventana al escritorio 4']" "[268435492, 335544372]"

  # Apps (Meta+T para alternar Tiling más rápido sin Shift)
  register_desktop_shortcut "kitty.desktop" "kitty" "[285212676, 201326676]"
  set_foreign "['org.kde.krunner.desktop', '_launch', 'KRunner', 'KRunner']" "[268435488, 268435538, 134217760]"
  register_desktop_shortcut "toggle-tiling.desktop" "Alternar Tiling (Krohnkite)" "[268435540]"
  if [[ -f /usr/share/applications/brave-browser.desktop ]]; then
    register_desktop_shortcut "brave-browser.desktop" "Brave Web Browser" "[268435522]"
  fi
  fi

  if [[ -f /usr/share/applications/brave-browser.desktop ]]; then
    xdg-settings set default-web-browser brave-browser.desktop >/dev/null 2>&1 || true
  fi

  # Recargar sesión Plasma y guardar checkpoint instalado
  if [[ "$has_plasma_session" == "true" ]]; then
    if command -v dbus-send >/dev/null 2>&1; then
      dbus-send --session --type=signal /KGlobalSettings org.kde.KGlobalSettings.notifyChange int32:0 int32:0 >/dev/null 2>&1 || true
      dbus-send --session --type=signal /KGlobalSettings org.kde.KGlobalSettings.notifyChange int32:2 int32:0 >/dev/null 2>&1 || true
      dbus-send --session --type=signal /KGlobalSettings org.kde.KGlobalSettings.notifyChange int32:4 int32:0 >/dev/null 2>&1 || true
      dbus-send --session --type=signal /KGlobalSettings org.kde.KGlobalSettings.notifyChange int32:5 int32:0 >/dev/null 2>&1 || true
    fi
    qdbus6 org.kde.KWin /KWin reconfigure >/dev/null 2>&1 || true
    systemctl --user restart plasma-plasmashell.service >/dev/null 2>&1 || true
    sleep 2
  fi

  "${HOME}/.local/bin/kde-checkpoint" save hypr-optimized --force
}

configure_internal_disks() {
  mkdir -p "${HOME}/.local/bin"
  if [[ -f "${FILES_DIR}/bin/mount-disks" ]]; then
    cp -a "${FILES_DIR}/bin/mount-disks" "${HOME}/.local/bin/mount-disks"
    chmod +x "${HOME}/.local/bin/mount-disks"
  fi
  if [[ -f "${FILES_DIR}/bin/set-games-drive" ]]; then
    cp -a "${FILES_DIR}/bin/set-games-drive" "${HOME}/.local/bin/set-games-drive"
    chmod +x "${HOME}/.local/bin/set-games-drive"
  fi

  if [[ "$SKIP_DISKS" == "true" ]]; then
    echo "==> [Discos] Saltando asistente de montaje de particiones (--skip-disks)."
    return 0
  fi

  if ! command -v python3 >/dev/null 2>&1 || [[ ! -x "${HOME}/.local/bin/mount-disks" ]]; then
    return 0
  fi

  if "${HOME}/.local/bin/mount-disks" --has-candidates; then
    "${HOME}/.local/bin/mount-disks" || true
  else
    echo "==> [Discos] No se detectaron particiones internas adicionales sin montar."
  fi
}

start_sudo_keepalive() {
  echo "==> Solicitando permisos sudo una sola vez para toda la instalación..."
  sudo -v
  (
    sleep_pid=""
    trap '[[ -n "$sleep_pid" ]] && kill "$sleep_pid" 2>/dev/null || true; exit 0' TERM INT
    while kill -0 "$$" 2>/dev/null; do
      sleep 50 &
      sleep_pid=$!
      wait "$sleep_pid" 2>/dev/null || exit 0
      sudo -n true 2>/dev/null || exit 0
    done
  ) </dev/null >/dev/null 2>&1 &
  SUDO_KEEPALIVE_PID=$!
}

sync_system_packages() {
  if [[ "$SKIP_PACKAGES" == "true" || "$SYSTEM_SYNCED" == "true" ]]; then
    return 0
  fi
  echo "==> [Sistema] Sincronizando repositorios y actualizando sistema base (pacman -Syu)..."
  sudo pacman -Syu --noconfirm
  SYSTEM_SYNCED=true
}

configure_git_identity() {
  if ! command -v git >/dev/null 2>&1 || [[ ! -t 0 ]]; then
    return 0
  fi

  local git_name
  git_name="$(git config --global --get user.name 2>/dev/null || true)"
  if [[ -n "$git_name" ]]; then
    return 0
  fi

  echo ""
  echo "==> [Git] No tienes configurado user.name/user.email global en Git."
  local ans=""
  read -r -p "¿Quieres configurarlo ahora? [s/N]: " ans || ans="n"
  case "${ans,,}" in
    s|si|sí|y|yes)
      local new_name="" new_email=""
      read -r -p "    Nombre para Git (user.name): " new_name || new_name=""
      read -r -p "    Email para Git (user.email): " new_email || new_email=""
      if [[ -n "$new_name" ]]; then
        git config --global user.name "$new_name"
      fi
      if [[ -n "$new_email" ]]; then
        git config --global user.email "$new_email"
      fi
      git config --global init.defaultBranch main
      echo "    OK: configuración global de Git guardada (rama por defecto: main)."
      if command -v gh >/dev/null 2>&1 && ! gh auth status >/dev/null 2>&1; then
        echo "    Consejo: cuando quieras conectar GitHub CLI, ejecuta 'gh auth login'."
      fi
      ;;
    *)
      echo "==> [Git] Configuración de identidad Git omitida."
      ;;
  esac
}

# ------------------------------------------------------------------------------
# Ejecución principal
# ------------------------------------------------------------------------------
detect_distro_and_helpers

if [[ "$LIST_SOFTWARE" == "true" ]]; then
  show_software_catalog
  exit 0
fi

select_install_mode

if [[ "$INSTALL_THEME" == "false" ]] && ! has_any_software_selected; then
  echo "No se ha seleccionado ningún bloque de software. Nada que instalar."
  exit 0
fi

start_sudo_keepalive
setup_btrfs_snapper_pre
sync_system_packages

if [[ "$INSTALL_SOFTWARE" == "true" ]] && has_any_software_selected; then
  install_user_software
  if is_software_selected virt; then
    configure_libvirt_and_ufw
  fi
  if is_software_selected pob; then
    install_flatpak_apps
  fi
  if is_software_selected poe-trade; then
    install_poe_appimages
  fi
  if is_software_selected gaming || is_software_selected battlenet || is_software_selected mount-disks; then
    mkdir -p "${HOME}/.local/bin"
    if [[ -f "${FILES_DIR}/bin/set-games-drive" ]]; then
      cp -a "${FILES_DIR}/bin/set-games-drive" "${HOME}/.local/bin/set-games-drive"
      chmod +x "${HOME}/.local/bin/set-games-drive"
    fi
  fi
  if is_software_selected gaming; then
    mkdir -p "${HOME}/.local/bin" "${HOME}/.local/share/applications"
    if [[ -f "${FILES_DIR}/bin/heroic-categorize" ]]; then
      cp -a "${FILES_DIR}/bin/heroic-categorize" "${HOME}/.local/bin/heroic-categorize"
      chmod +x "${HOME}/.local/bin/heroic-categorize"
    fi
    if [[ -f "${FILES_DIR}/bin/heroic-launch" ]]; then
      cp -a "${FILES_DIR}/bin/heroic-launch" "${HOME}/.local/bin/heroic-launch"
      chmod +x "${HOME}/.local/bin/heroic-launch"
      heroic_desktop=""
      heroic_desktop_name=""
      for heroic_desktop_name in com.heroicgameslauncher.hgl.desktop heroic.desktop; do
        if [[ -f "/usr/share/applications/${heroic_desktop_name}" ]]; then
          heroic_desktop="/usr/share/applications/${heroic_desktop_name}"
          break
        fi
      done
      if [[ -n "$heroic_desktop" ]]; then
        sed -E "s#^Exec=[^[:space:]]*heroic([[:space:]]|\$)#Exec=${HOME}/.local/bin/heroic-launch\1#" \
          "$heroic_desktop" > "${HOME}/.local/share/applications/${heroic_desktop_name}"
        if command -v update-desktop-database >/dev/null 2>&1; then
          update-desktop-database "${HOME}/.local/share/applications" >/dev/null 2>&1 || true
        fi
      fi
    fi
  fi
  if is_software_selected battlenet; then
    install_battlenet
  fi
  if is_software_selected jci-drawing; then
    install_jci_drawing
  fi
  if is_software_selected mount-disks; then
    configure_internal_disks
  fi
  if is_software_selected dev-ai; then
    configure_git_identity
  fi
  if [[ "$INSTALL_THEME" == "false" ]] && command -v kbuildsycoca6 >/dev/null 2>&1; then
    kbuildsycoca6 --noincremental >/dev/null 2>&1 || true
  fi
fi

if [[ "$INSTALL_THEME" == "true" ]]; then
  install_theme_dependencies
  cleanup_duplicate_packages
  install_kde_theme_and_config
fi

setup_btrfs_snapper_post

echo ""
echo "=================================================================="
echo " ¡Instalación completada! (modo: ${MODE})"
if [[ "$INSTALL_SOFTWARE" == "true" ]] && has_any_software_selected; then
  print_selected_software_summary
  if is_software_selected mount-disks; then
    echo " - Para montar particiones internas más adelante: ~/.local/bin/mount-disks"
  fi
  if is_software_selected gaming; then
    echo " - Para categorizar tu biblioteca de Heroic y generar catálogo HTML: ~/.local/bin/heroic-categorize --apply"
  fi
  if is_software_selected battlenet; then
    echo " - Para abrir/completar Battle.net: menú de aplicaciones o comando 'battlenet'"
  fi
  if is_software_selected jci-drawing; then
    echo " - Para abrir JCI Drawing: menú de aplicaciones o comando 'jci-drawing'"
  fi
  if is_software_selected virt; then
    echo " - Nota: cierra sesión y vuelve a entrar para aplicar el grupo 'libvirt'"
  fi
fi
if [[ "$INSTALL_THEME" == "true" ]]; then
  echo " - Pulsa Meta + Espacio para el buscador flotante (KRunner)"
  echo " - Pulsa Meta + Enter para Kitty + Fish + Starship"
  echo " - Pulsa Meta + T para activar/desactivar Tiling (Meta + Shift + T = Tile Layout)"
  echo " - Haz clic en el icono de teclado (⌨) de la barra para ver atajos"
  echo " - Si quieres revertir KDE: kde-checkpoint restore original"
fi
if [[ "$BTRFS_ROOT_READY" == "true" || "$BTRFS_HOME_READY" == "true" ]]; then
  echo " - Snapshots Btrfs FIJOS creados (antes y después)"
fi
echo "=================================================================="
