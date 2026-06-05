# GPU-Remote-Desktop (CUDA + Vulkan + KasmVNC)

[![build-image](https://github.com/david-256/unreal-engine-container/actions/workflows/build-image.yml/badge.svg)](https://github.com/david-256/unreal-engine-container/actions/workflows/build-image.yml)

Ein einsatzbereites Container-Image für einen **GPU-beschleunigten Linux-Desktop,
den du im Webbrowser bedienst** – verschlüsselt über HTTPS und durch ein Passwort
geschützt. Es ist für Cloud-GPU-Hoster mit NVIDIA-Karten gebaut (z. B.
[Runpod](https://runpod.io)) und darauf abgestimmt, schwere 3D-Software wie den
**Unreal-Engine**-Editor auszuführen.

Stell es dir wie deine eigene Remote-Workstation vor: GPU-Pod starten, URL öffnen,
Passwort eingeben – und du bist auf einem vollwertigen Linux-Desktop mit einer
echten NVIDIA-GPU dahinter.

## Worum geht es in diesem Projekt?

Moderne 3D-Werkzeuge – Game-Engines, Renderer, Simulatoren – brauchen eine
leistungsfähige GPU. Nicht jeder Rechner hat eine. Statt Hardware zu kaufen,
kannst du eine Cloud-GPU stundenweise mieten und einen vollständigen grafischen
Desktop aus jedem Browser steuern – auch von einem Laptop ganz ohne dedizierte
Grafikkarte. Dieses Image bündelt alles dafür: den GPU-Stack (CUDA +
Vulkan/OpenGL), einen schlanken Desktop und einen sicheren, browserbasierten
Remote-Desktop-Server – mit besonderem Augenmerk auf gestochen scharfe Darstellung
auf hochauflösenden (4K-)Monitoren.

## Funktionen

- 🖥️ **Browser-Desktop** über [KasmVNC](https://github.com/kasmtech/KasmVNC) –
  kein Client nötig, läuft in jedem modernen Browser.
- 🔒 **HTTPS + Passwort** – die Verbindung ist verschlüsselt und der Desktop ist
  durch ein Passwort gesichert; eine geleakte/erratene URL allein gewährt also
  keinen Zugriff.
- 🎮 **NVIDIA-GPU-ready** – CUDA-Runtime plus Vulkan- und OpenGL-Loader, damit
  GPU-beschleunigte Apps (Unreal nutzt unter Linux Vulkan) auf der echten GPU
  laufen.
- 🟦 **Unreal-Engine-freundlich** – alle gängigen Engine-Laufzeitbibliotheken sind
  vorinstalliert; ein Helfer installiert die Engine bei Bedarf auf ein persistentes
  Volume.
- 🖼️ **4K-/HiDPI-fähig** – dynamische Auflösung, die deinem Browserfenster folgt,
  plus einstellbare DPI-Skalierung für scharfe, korrekt dimensionierte
  Oberflächen.
- 🔊 **Audio** wird zum Browser gestreamt.
- ⚙️ **Vollständig über Umgebungsvariablen konfigurierbar** – Passwörter und
  Tuning liegen in Umgebungsvariablen (siehe Tabelle unten); nichts Sensibles ist
  ins Image eingebacken.
- 🤖 **Automatische öffentliche Builds** – jeder Versions-Tag wird von GitHub
  Actions gebaut und in die GitHub Container Registry (GHCR) veröffentlicht –
  kostenlos und öffentlich.

## Funktionsweise

```
Browser  ──HTTPS──▶  Runpod-Proxy  ──HTTP──▶  KasmVNC (:6901)  ──▶  XFCE-Desktop
                     (gültiges TLS)           (Passwort-Auth)        + NVIDIA-GPU
                                                                     (CUDA/Vulkan)
```

- **Basis:** `nvidia/cuda` (Ubuntu 22.04) – stellt die CUDA-Runtime bereit; das
  NVIDIA Container Toolkit auf dem Host injiziert zur Laufzeit den GPU-Treiber
  sowie die Vulkan- und OpenGL-Bibliotheken.
- **Desktop:** eine schlanke XFCE-Sitzung.
- **Fernzugriff:** KasmVNC liefert den Desktop an den Browser aus und erzwingt das
  Passwort. Hinter dem Runpod-Proxy läuft es als reines HTTP, und der Proxy liefert
  ein gültiges HTTPS-Zertifikat; für direkten/lokalen Einsatz kann es selbst
  self-signed HTTPS ausliefern (`KASM_SSL=true`).

---

## Schnellstart auf Runpod

1. **Eigenes Template anlegen** (Runpod → *Templates* → *New Template*):
   - **Container-Image:** `ghcr.io/david-256/unreal-engine-container:latest`
   - **Container-Disk:** großzügig, falls du Unreal installierst (z. B. **30 GB**).
   - **Volume-Disk:** groß genug für Engine + Projekte – **150 GB+** empfohlen –
     gemountet unter **`/workspace`**.
   - **Expose HTTP Ports:** `6901`
   - **Umgebungsvariablen:** mindestens `VNC_PW` setzen (siehe Tabelle unten).
2. **Pod deployen** aus dem Template auf einer GPU deiner Wahl.
3. Wenn der Pod läuft, den **HTTP-6901**-Endpunkt öffnen. Runpod gibt dir eine URL
   wie `https://<POD_ID>-6901.proxy.runpod.net` mit gültigem HTTPS-Zertifikat.
4. Mit Benutzer **`kasm_user`** und dem in `VNC_PW` gesetzten Passwort anmelden.
   (Hast du keins gesetzt, wird ein zufälliges erzeugt und in den **Pod-Logs**
   ausgegeben – Logs öffnen, um es zu lesen.)

> Die Proxy-URL ist halbwegs vorhersehbar – **das Passwort ist also der eigentliche
> Schutz deines Desktops. Setze immer ein starkes `VNC_PW`.**

## Schnellstart lokal (mit NVIDIA-GPU)

Benötigt Docker und das [NVIDIA Container Toolkit](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html).

```bash
docker run -d --rm --gpus all \
  --shm-size=1g \
  -p 6901:6901 \
  -e VNC_PW="bitte-aendern" \
  -v ue-workspace:/workspace \
  ghcr.io/david-256/unreal-engine-container:latest

# dann http://localhost:6901 öffnen  (Benutzer: kasm_user)
```

Oder das mitgelieferte `docker-compose.yml` nutzen (vorher Image/Passwort anpassen):

```bash
docker compose up
```

---

## Umgebungsvariablen

| Variable | Standard | Beschreibung |
|---|---|---|
| `VNC_PW` | _(zufällig, in Logs ausgegeben)_ | **Login-Passwort des Desktops. Setze das.** Ohne Angabe wird ein starkes zufälliges erzeugt und einmalig in den Logs angezeigt. |
| `VNC_USER` | `kasm_user` | Benutzername für das Login. |
| `VNC_RESOLUTION` | `1920x1080` | Anfangsauflösung. KasmVNC passt sich automatisch an dein Browserfenster an – das ist also v. a. die Startgröße. |
| `VNC_DPI` | `96` | UI-/Schrift-Skalierung (DPI). Für einen 4K-Monitor `144` (150 %) oder `192` (200 %) verwenden. |
| `KASM_PORT` | `6901` | Web-Port im Container (auf Runpod diesen exposen). |
| `KASM_SSL` | `false` | `false` = reines HTTP ausliefern (richtig hinter dem Runpod-Proxy, der HTTPS liefert). `true` = self-signed HTTPS direkt ausliefern (lokal/direkt). |
| `KASM_FRAMERATE` | `30` | Maximale Bilder/Sekunde im Stream. Für flüssigere Bewegung auf `60` erhöhen (mehr Bandbreite). |
| `KASM_HW3D` | `false` | `true` aktiviert GPU-Framebuffer-Beschleunigung von KasmVNC (benötigt einen DRI-Render-Node). |
| `DRINODE` | `/dev/dri/renderD128` | Render-Node, der bei `KASM_HW3D=true` genutzt wird. |
| `NVIDIA_VISIBLE_DEVICES` | `all` | Welche GPUs im Container sichtbar sind. |
| `NVIDIA_DRIVER_CAPABILITIES` | `all` | Treiber-Capabilities; muss `graphics` für Vulkan enthalten (in `all` enthalten). |
| `UNREAL_DOWNLOAD_URL` | _(leer)_ | Direktlink zu einem **vorgebauten Linux-Unreal-Engine**-Archiv aus deinem Epic-Konto (vom Installer genutzt). |
| `UNREAL_INSTALL_DIR` | `/workspace/UnrealEngine` | Wohin die Engine installiert wird (auf das persistente Volume). |
| `AUTO_INSTALL_UNREAL` | `false` | `true` startet den Unreal-Installer automatisch beim Start (benötigt `UNREAL_DOWNLOAD_URL`). |
| `WORKSPACE_DIR` | `/workspace` | Persistentes Datenverzeichnis – dein Volume hier mounten. |
| `TZ` | `UTC` | Zeitzone, z. B. `Europe/Berlin`. |

Es wird **niemals** ein Passwort oder anderes Geheimnis ins Image eingebacken –
alles wird zur Laufzeit über diese Variablen übergeben.

---

## Unreal Engine installieren

> **Die Unreal Engine ist bewusst *nicht* im Image enthalten.** Die EULA von Epic
> verbietet die Weitergabe der Engine in einem öffentlichen Image, deshalb
> installierst du sie selbst aus deinem eigenen Epic-Konto. Sie landet auf dem
> `/workspace`-Volume und bleibt damit über Pod-Neustarts erhalten – du lädst sie
> pro Volume nur einmal herunter.

**Download-Link besorgen**

1. Bei <https://www.unrealengine.com/en-US/linux> mit deinem Epic-Konto anmelden.
2. Das aktuelle *Unreal Engine for Linux*-Archiv herunterladen **oder** den
   Download starten und den Direktlink kopieren (Rechtsklick → *Link kopieren*).

**Installieren** (im Desktop ein Terminal öffnen):

```bash
UNREAL_DOWNLOAD_URL="<deinen Link einfügen>" /opt/gpu-desktop/install-unreal.sh
```

Oder `UNREAL_DOWNLOAD_URL` als Pod-Umgebungsvariable setzen und entweder das Skript
ausführen, auf das Desktop-Icon **„Install Unreal Engine"** doppelklicken oder
`AUTO_INSTALL_UNREAL=true` setzen, um beim ersten Start zu installieren.

Das Archiv ist groß (typisch 20–40 GB) – stell sicher, dass dein `/workspace`-Volume
genug Platz hat. Der Download wird bei Unterbrechung fortgesetzt.

**Editor starten**

```bash
/opt/gpu-desktop/launch-unreal.sh
# optional mit einem Projekt:
/opt/gpu-desktop/launch-unreal.sh /workspace/MeinProjekt/MeinProjekt.uproject
```

Oder das Desktop-Icon **„Unreal Editor"** nutzen. Unter Linux rendert Unreal
standardmäßig über **Vulkan** auf der NVIDIA-GPU.

> Lieber **aus dem Quellcode bauen**? GitHub-Konto mit Epic verknüpfen,
> `EpicGames/UnrealEngine` klonen, dann `Setup.sh`, `GenerateProjectFiles.sh` und
> `make` nach `/workspace` ausführen. Die Laufzeit-Abhängigkeiten des Editors sind
> in diesem Image bereits enthalten.

---

## 4K-/HiDPI-Tipps

- KasmVNC passt die Desktop-Auflösung an dein Browserfenster an. **Maximiere den
  Browser** (oder geh in den Vollbildmodus) auf deinem 4K-Monitor, um ein echtes,
  hochaufgelöstes, scharfes Bild zu bekommen.
- Erhöhe `VNC_DPI`, damit die Oberfläche nicht winzig ist: probiere `144` (150 %)
  oder `192` (200 %).
- Für flüssigere Bewegung bei hoher Auflösung `KASM_FRAMERATE` erhöhen (z. B. `60`)
  – das braucht mehr Bandbreite.
- In der KasmVNC-Werkzeugleiste (linker Bildschirmrand) kannst du die
  Stream-Qualität anpassen; wähle höhere Qualität für schärfere Standbilder.
- In Unreal *Editor Preferences → Appearance → Enable High DPI Support* aktivieren
  für eine scharfe Editor-Oberfläche.

## GPU prüfen

Im Desktop ein Terminal öffnen und ausführen:

```bash
nvidia-smi          # sollte deine GPU auflisten
vulkaninfo | head   # sollte ein NVIDIA-Vulkan-Gerät melden
glxinfo -B          # OpenGL-Renderer-Infos
```

Zeigt `nvidia-smi` nichts an, hat der Pod keine GPU – oder (lokal) hast du
`--gpus all` vergessen.

---

## Image-Tags & automatische Builds

Images werden nach **GHCR** veröffentlicht, kostenlos und öffentlich:

```
ghcr.io/david-256/unreal-engine-container:latest     # neuestes vom main-Branch
ghcr.io/david-256/unreal-engine-container:1.2.3      # ein bestimmtes Release
ghcr.io/david-256/unreal-engine-container:1.2        # neuestes 1.2.x
```

Der GitHub-Actions-Workflow (`.github/workflows/build-image.yml`) läuft bei jedem
Push. Er **veröffentlicht** nur für den `main`-Branch und für Versions-Tags;
andere Branches und Pull Requests werden nur zur Validierung gebaut.

**Ein Release erstellen** (löst einen veröffentlichten, versionierten Build aus):

```bash
git tag v1.0.0
git push origin v1.0.0
```

> Erstveröffentlichung: Nach dem ersten erfolgreichen Tag-Build das Paket auf
> GitHub öffnen (dein Profil → *Packages*) und seine Sichtbarkeit auf **Public**
> stellen, falls nicht schon geschehen. GHCR-Pakete sind standardmäßig privat.

## Lokal bauen

```bash
docker build -t gpu-remote-desktop .
# CUDA bei Bedarf anheben:
docker build --build-arg CUDA_TAG=12.6.3-runtime-ubuntu22.04 -t gpu-remote-desktop .
```

---

## Sicherheitshinweise

- **Setze immer ein starkes `VNC_PW`.** Die Runpod-Proxy-URL ist erratbar; das
  Passwort ist deine eigentliche Zugriffskontrolle.
- Hinter dem Runpod-Proxy bekommst du verschlüsseltes HTTPS automatisch. Für
  direkte/lokale Exposition `KASM_SSL=true` setzen, um HTTPS auszuliefern
  (self-signed; der Browser warnt einmalig).
- Das Image enthält **keine Geheimnisse und keine persönlichen Daten** – alle
  Zugangsdaten werden zur Laufzeit über Umgebungsvariablen übergeben.
- Behandle den Pod als Einzelnutzer-Workstation; expose keine Ports, die du nicht
  brauchst.

## Lizenz der Unreal Engine

Die Unreal Engine gehört Epic Games und unterliegt der
[Unreal Engine EULA](https://www.unrealengine.com/eula). Die EULA erlaubt es
**nicht**, die Engine in einem öffentlichen Container-Image weiterzugeben – genau
deshalb wird dieses Image *ohne* sie ausgeliefert und installiert sie stattdessen
aus deinem eigenen Konto. Die MIT-Lizenz in diesem Repo deckt nur den Wrapper ab
(Dockerfile, Skripte, Doku).

## Fehlerbehebung

| Symptom | Lösung |
|---|---|
| Schwarzer Bildschirm nach Login | Ein paar Sekunden warten; wenn es bleibt, `--shm-size` erhöhen (`1g`+) und die Pod-Logs prüfen. |
| `nvidia-smi` nicht gefunden / keine GPU | Auf Runpod einen GPU-Pod nutzen oder lokal `--gpus all` ergänzen; NVIDIA Container Toolkit installieren. |
| Vulkan sieht die GPU nicht | Sicherstellen, dass `NVIDIA_DRIVER_CAPABILITIES` `graphics` enthält (Standard `all`). `vulkaninfo` prüfen. |
| Runpod-Seite lädt nicht | Prüfen, dass Port `6901` als **HTTP**-Port exposed ist und `KASM_SSL` auf `false` steht (Standard), damit der Proxy das HTTP-Backend erreicht. |
| Passwort vergessen | `VNC_PW` setzen und Pod neu starten, oder das generierte aus den Logs lesen. |
| Desktop-Icons starten nicht | Rechtsklick aufs Icon → *Allow Launching* (XFCE markiert neue Starter als nicht vertrauenswürdig). |
| Unreal-Editor startet nicht | `/opt/gpu-desktop/launch-unreal.sh` im Terminal ausführen, um Fehler zu sehen; sicherstellen, dass die Installation fertig ist und `/workspace` Platz hat. |

## Lizenz

MIT – siehe [LICENSE](LICENSE). Die Unreal Engine wird separat von Epic Games
lizenziert und ist nicht Teil dieses Repos oder Images.
