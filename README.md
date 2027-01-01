# KDE Plasma 6 · Ronin Noir + Estética Hyprland (`kde-hypr-setup`)

Paquete portable y autocontenido para replicar tu entorno completo (software y/o escritorio **KDE Plasma 6 Wayland** con estética **Hyprland + Ronin Noir**) en **CachyOS** u otras distribuciones basadas en **Arch Linux**.

## Detección automática y modos de instalación
Al ejecutar `./install.sh`, el instalador:
1. **Detecta automáticamente la distribución:** diferencia **CachyOS** (usando sus repos y `shelly` para AUR) frente a **otras distros Arch** (añadiendo dependencias necesarias y usando `paru`/`yay` para AUR).
2. **Pregunta qué deseas instalar** *(o puedes pasarlo directo por parámetro)*:
   * **1) Completo (`--full`):** Software + Tema KDE Ronin Noir / Hyprland.
   * **2) Solo software (`--software-only`):** Instala tus aplicaciones, QEMU/libvirt + UFW, Flatpak y AppImages sin tocar la apariencia de KDE, atajos, Login ni Limine.
   * **3) Solo tema KDE (`--theme-only`):** Aplica Ronin Noir, barra, Krohnkite, Kitty/Fish/Starship, atajos, Login y Limine (instalando solo las dependencias visuales del tema).

---

## Qué incluye

### Red de seguridad Btrfs + Snapper + `kde-checkpoint`
* Configura Snapper en **`root`** y **`home`** (si son Btrfs) y activa `snapper-timeline.timer` y `snapper-cleanup.timer`.
* Crea **snapshots FIJOS** de `root` y `home` **antes** y **después** de la instalación, sincronizando Limine si está instalado.
* En modo tema/completo, instala `kde-checkpoint` y guarda el estado original de usuario (`original`) para restaurar KDE en segundos.

### Software incluido (modos Completo / Solo software)
* **Navegador y ofimática:** `brave-bin` (predeterminado + `Meta + B`), `onlyoffice-bin`.
* **Desarrollo e IA:** `github-cli` (`gh`), `opencode`, `opencode-desktop`, `antigravity` *(+ `antigravity-cli` en CachyOS)*, `visual-studio-code-bin`, y configuración opcional de identidad global de Git si aún está vacía.
* **Contraseñas y utilidades:** `chipass`, `flatpak` *(+ `shelly-flatpak-backend` en CachyOS)*, `fuse2`, y asistente interactivo **`mount-disks`** *(detecta particiones internas sin montar, permite ignorar permanentemente las que no quieras con `i <n>` / `i todo` en `~/.config/kde-hypr-setup/mount-disks-ignore` —ocultándolas también en Dolphin mediante regla udev `UDISKS_IGNORE=1`—, revisarlas con `--all` o restablecer con `--reset-ignored`, y añade solo las elegidas a `/etc/fstab` por `UUID` con `nofail`, backup y reversión automática si falla el montaje; más `partitionmanager` en Arch puro)*.
* **Electrónica / Reparación (Wine):** **JCI Drawing** *(descarga automática del instalador oficial de JCID en prefijo aislado `~/.wine-jcid` con `wine`, `winetricks`, `7zip`, `cabextract`, `vcrun2022` y `corefonts`, creando el lanzador `~/.local/bin/jci-drawing` y el acceso directo en el menú)*.
* **Virtualización (QEMU/KVM):** `virt-manager` *(con lanzador `GDK_BACKEND=x11` para evitar cierres GTK3/SPICE en Wayland)*, `qemu-desktop`, `libvirt`, `edk2-ovmf` *(+ `dnsmasq` en Arch puro)*, habilita `libvirtd`, añade tu usuario al grupo `libvirt`, activa el autostart de la red NAT `default` (`virbr0`, omitiéndolo automáticamente si ya estás dentro de una VM en `192.168.122.0/24`) y configura las **reglas portables en UFW**.
* **Gaming:**
  * En **CachyOS:** `cachyos-gaming-applications`.
  * En **otra distro Arch:** `steam`, `lutris`, `gamescope`, `mangohud`, `lib32-mangohud`, `goverlay` y `heroic-games-launcher-bin` *(más `git`, `base-devel`, `dolphin` y `btrfs-assistant`)*.
  * **Flatpak (Flathub):** `community.pathofbuilding.PathOfBuilding` (Path of Building).
  * **AppImages (descarga automática de última release de GitHub):** **Awakened PoE Trade** y **Exiled Exchange 2** (integrados con Shelly si está presente, o en `~/.local/bin` + `.desktop`).
  * **Battle.net (`umu-launcher` + Proton):** descarga automática de `Battle.net-Setup.exe` en prefijo aislado `~/.wine-battlenet` usando `proton-cachyos-slr` en CachyOS *(o `GE-Proton` automático en Arch)*, creando el lanzador `~/.local/bin/battlenet` y el acceso directo en el menú de aplicaciones.
  * **Unidad de juegos (`set-games-drive`):** ejecuta `~/.local/bin/set-games-drive /mnt/juegos` *(o acéptalo al montar una partición Linux en `mount-disks`)* para configurar automáticamente **Steam** (`SteamLibrary`), **Battle.net** (`G:\`), **Lutris** y **Heroic** en esa unidad.
  * **Categorizador de Heroic (`heroic-categorize` + wrapper automático `heroic-launch`):** analiza tu biblioteca local de Heroic (Epic, GOG y Amazon) contra Steam/SteamSpy con caché persistente, genera un catálogo HTML interactivo en `~/.local/share/heroic-catalog.html` y crea categorías de géneros + valoración (`⭐ 90%+`, `⭐ 80-89%`, etc.) en Heroic *(se actualiza automáticamente al abrir/cerrar Heroic desde el menú sin retrasar el arranque, con backup rotado de `config.json`)*.

### Escritorio y tema visual (modos Completo / Solo tema KDE)
* **Barra superior fija (sin saltos) de píldoras nativas Ronin Noir** (obsidiana `#16161b`, `JetBrainsMono Nerd Font Bold`, sin Panel Colorizer):
  * **Izquierda:** Workspaces `1 2 3 4` + Monitor Temperatura (`°C`) · CPU · RAM + **Música MPRIS auto-ocultable** *(solo aparece cuando hay reproducción activa, con controles en la píldora y popup con carátula)*
  * **Centro:** Tiempo en tu ubicación *(popup con previsión de 5 días)* + Fecha y hora con calendario popup
  * **Derecha:** **Batería + Perfil de energía** *(solo se añade si el equipo tiene batería)* + Audio y Micrófono interactivos + Bandeja del sistema *(con indicador de **Bloq Mayús** siempre visible junto a `cachy-update`, y portapapeles/dispositivos/control multimedia duplicado en ocultos)* + **leyenda interactiva de atajos (`⌨`)**
* **Efectos KWin estilo Hyprland:**
  * **`KDE Rounded Corners`** (`kwin-effect-rounded-corners`): esquinas redondeadas de 10 px y **borde activo carmesí (`#d9384e`, sin animación pesada)** incluso en ventanas en mosaico *(con recompilación automática desde AUR si cambia el ABI de KWin)*.
  * **`Better Blur DX`** (`kwin-effects-better-blur-dx`): desenfoque limpio con esquinas de 10 px forzado solo en Kitty, Dolphin y Konsole *(con fallback automático al blur nativo si falla el ABI)*.
  * **Esquinas activas (*hot corners*) desactivadas** para evitar abrir la Vista general por accidente al rozar con el ratón.
* **Tiling automático (`Krohnkite 0.9.9.2` incluido offline y parcheado para descarga limpia y escritorios independientes por monitor en Plasma 6.8+):** sin barras de título en mosaico, gaps simétricos de 12 px, `FocusFollowsMouse` (50 ms) al activar tiling, escritorios virtuales independientes por pantalla (`PerOutputVirtualDesktops=true`), overlays de PoE ignorados, y alternancia instantánea con `Meta + T` *(restaurando `Meta + Flechas` para acoplado rápido en modo normal)*.
* **Buscador integrado (`KRunner` flotante):** `Meta + Espacio` / `Meta + R` / `Alt + Espacio`.
* **Dolphin:** configurado para abrir siempre en tu carpeta personal (`Home`) al iniciar en lugar de restaurar las carpetas abiertas al cerrar.
* **Terminal (`Kitty` + `Fish` + `Starship`)** con perfiles de fuente rápidos (`Ctrl+Alt+1` = `9.5` para 14.6", `Ctrl+Alt+2` = `11.5` para 34").
* **Tema visual completo y arranque silencioso:** paleta **`Ronin Noir`** en escritorio, apps **GTK3/GTK4 y Flatpak** *(modo oscuro + iconos + cursor sincronizados)*, pantalla de bloqueo *(sin controles multimedia)*, **Plasma Login Manager** y **Limine** *(fondo transparente a pantalla completa + arranque silencioso sin texto de consola)* con `ronin-crimson-peaks.jpg` *(conservando también `ronin-moon-torii.jpg` en `files/wallpapers/`)*, fuentes `Inter` + `JetBrainsMono Nerd Font`, iconos `Tela-circle-dracula-dark` y cursor unificado **`RoninNoir-Crimson`** *(todos los cursores de redimensionado en carmesí `#d9384e`)*.
* **Limpieza opcional de duplicados:** pregunta antes de desinstalar `alacritty`, `firefox`, `cachy-browser` o packs de iconos no usados (o usa `--clean-duplicates` / `--no-clean-duplicates`).

---

## Cómo aplicarlo en otro equipo

### Opción 1: Clonar y ejecutar *(recomendada, permite actualizar luego con `git pull`)*
```bash
git clone https://github.com/Juanjosesanchezgil/kde-hypr-setup.git
cd kde-hypr-setup
./install.sh
```

### Opción 2: En una sola línea *(usar y tirar en `/tmp`)*
```bash
git clone --depth 1 https://github.com/Juanjosesanchezgil/kde-hypr-setup.git /tmp/kde-hypr-setup && /tmp/kde-hypr-setup/install.sh
```

### Opciones útiles del instalador
* `./install.sh --list-software` — Mostrar todo el software y dependencias que se instalarán *(sin pedir `sudo` ni instalar nada)*
* `./install.sh --select-software` — Abrir el selector interactivo para marcar/desmarcar qué bloques de software instalar *(también disponible desde el menú interactivo normal)*
* `./install.sh --software brave,dev-ai,jci-drawing` — Instalar únicamente los bloques indicados por ID *(separados por coma; combinable con `--full` o `--software-only`)*
* `./install.sh --full` — Todo (software + tema) sin preguntar modo
* `./install.sh --software-only` — Solo software y configuración de QEMU/UFW
* `./install.sh --theme-only` — Solo tema y escritorio KDE *(ejecútalo desde una sesión gráfica activa de Plasma para aplicar la barra y los atajos en vivo)*
* `./install.sh --skip-packages` — Aplicar configuraciones sin ejecutar `pacman`/AUR/Flatpak
* `./install.sh --skip-btrfs` — Omitir configuración y snapshots de Snapper
* `./install.sh --skip-disks` — Omitir el asistente interactivo de montaje de particiones internas *(ejecutable aparte cuando quieras con `~/.local/bin/mount-disks`)*

---

## Cómo volver atrás en cualquier momento
```bash
~/.local/bin/kde-checkpoint restore original
```
> **Nota:** `kde-checkpoint` restaura la configuración de usuario (Plasma, KWin, atajos recargando `kglobalaccel`, Kitty/Fish/Konsole, cursor e iconos locales). Los cambios a nivel de sistema (`plasmalogin`, `Limine` y `/etc/sysctl.d/20-quiet-printk.conf`) conservan copias `.bak-original` y quedan además cubiertos por los snapshots Btrfs FIJOS de Snapper.

---

## Atajos principales incluidos

| Atajo | Acción |
| :--- | :--- |
| `Meta + Espacio` / `Meta + R` | Buscador flotante integrado (KRunner) |
| `Meta + Enter` / `Ctrl + Alt + T` | Abrir Kitty + Fish + Starship |
| `Meta + B` | Abrir Brave *(si está instalado)* |
| `Meta + E` | Abrir Dolphin |
| `Meta + Q` / `Meta + C` / `Alt + F4` | Cerrar ventana activa |
| `Meta + F` | Maximizar / restaurar ventana |
| `Meta + Shift + F` | Pantalla completa (Fullscreen) |
| `Meta + M` | Minimizar ventana (`Alt + Tab` recupera) |
| `Meta + V` | Flotar / acoplar ventana activa |
| `Meta + T` | Activar / desactivar Tiling + foco sigue al ratón |
| `Meta + Shift + T` | Volver al layout Tile de Krohnkite |
| `Meta + Flechas` / `H J K L` | Cambiar foco entre ventanas |
| `Meta + Shift + Flechas` / `H J K L` | Mover / intercambiar ventana en tiling |
| `Meta + Alt + Flechas` *(o `Meta + Flechas` sin tiling)* | Acoplar ventana a izquierda / derecha / arriba / abajo |
| `Meta + Ctrl + Flechas` / `H J K L` | Redimensionar ventana en tiling |
| `Meta + I` / `Meta + D` | Añadir / quitar ventanas en la columna izquierda (Tile) |
| `Meta + 1..4` | Cambiar a escritorio 1..4 |
| `Meta + Shift + 1..4` *(teclado US)* / `Meta + Ctrl + 1..4` | Enviar ventana a escritorio 1..4 |
| `Meta + O` | Cambiar foco al siguiente monitor |
| `Meta + Shift + O` | Enviar ventana al siguiente monitor |
| `Meta + Shift + Alt + Flechas` | Enviar ventana al monitor izquierda / derecha / arriba / abajo |
| `Ctrl + Alt + 1` / `Ctrl + Alt + 2` | Tamaño de fuente en Kitty (`9.5` / `11.5`) |

---

## Notas útiles (Dual-boot con Windows)

* **Evitar desfase horario entre Linux y Windows:** Linux guarda el reloj de la placa base en UTC y Windows en hora local. La solución más limpia es indicar a Windows que use UTC ejecutando en **PowerShell como Administrador**:
  ```powershell
  reg add "HKEY_LOCAL_MACHINE\System\CurrentControlSet\Control\TimeZoneInformation" /v RealTimeIsUniversal /t REG_DWORD /d 1 /f
  ```
  *(Alternativa desde Linux si no quieres tocar Windows: `sudo timedatectl set-local-rtc 1 --adjust-system-clock`).*
* **Particiones NTFS compartidas (`mount-disks`):** desactiva el **Inicio rápido** (*Fast Startup*) en las opciones de energía de Windows si montas discos NTFS de datos desde Linux para evitar que se monten en solo lectura. Para librerías de juegos de Steam/Proton se recomienda **Btrfs** o **ext4**.
