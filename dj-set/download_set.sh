#!/usr/bin/env bash
# ============================================================================
# download_set.sh - Set Happy Hardcore / Makina (~2 h) desde YouTube Music
#
# Uso (Git Bash en Windows o cualquier bash):
#   bash download_set.sh                         # maxima calidad real (mayor bitrate)
#   bash download_set.sh --aac-first             # tu cadena aac-first exacta
#   bash download_set.sh --browser chrome        # intentar cookies del navegador
#   bash download_set.sh --format dj             # WAV 44.1 kHz 16-bit
#   bash download_set.sh --format dj --dj-flac   # FLAC en vez de WAV
#
# NOTA (verificado en este PC): --cookies-from-browser FALLA con Chrome/Edge
# recientes (App-Bound Encryption). Para desbloquear AAC 256 kbps de YouTube
# Music Premium exporta un cookies.txt (formato Netscape) y ponlo junto a este
# script: se usara automaticamente.
# ============================================================================
set -euo pipefail
cd "$(dirname "$0")"

BROWSER=""
FORMAT="best"
AAC_FIRST=0
DJ_FLAC=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --browser)   BROWSER="$2"; shift 2 ;;
    --format)    FORMAT="$2"; shift 2 ;;
    --aac-first) AAC_FIRST=1; shift ;;
    --dj-flac)   DJ_FLAC=1; shift ;;
    -h|--help)   sed -n '2,16p' "$0"; exit 0 ;;
    *) echo "opcion desconocida: $1 (usa --help)"; exit 1 ;;
  esac
done

mkdir -p downloads

# ffmpeg: usa el del PATH o busca el de winget (necesario para WAV/FLAC y tags)
if ! command -v ffmpeg >/dev/null 2>&1; then
  FFDIR=$(ls -d "$HOME"/AppData/Local/Microsoft/WinGet/Packages/Gyan.FFmpeg*/ffmpeg-*-full_build/bin 2>/dev/null | head -n 1)
  [[ -n "$FFDIR" ]] && export PATH="$FFDIR:$PATH"
fi
command -v ffmpeg >/dev/null 2>&1 || { echo "ERROR: ffmpeg no encontrado. Instalalo con: winget install Gyan.FFmpeg"; exit 1; }

# Cookies: navegador si se pide; si no, cookies.txt si existe.
COOKIE_ARGS=()
if [[ -n "$BROWSER" ]]; then
  COOKIE_ARGS=(--cookies-from-browser "$BROWSER")
elif [[ -f cookies.txt ]]; then
  COOKIE_ARGS=(--cookies cookies.txt)
fi

# Seleccion de audio:
#   por defecto: stream de MAYOR bitrate disponible (Opus ~160k gratis,
#                AAC 256k si hay cookies de YTM Premium)
#   --aac-first: bestaudio[acodec=aac]/bestaudio[ext=webm]/bestaudio
#                (aac 256k gana SOLO con cookies Premium; sin ellas toma
#                 AAC 128k aunque exista Opus 160k)
if [[ $AAC_FIRST -eq 1 ]]; then
  FORMAT_ARGS=(-f "bestaudio[acodec=aac]/bestaudio[ext=webm]/bestaudio")
else
  FORMAT_ARGS=(-f "bestaudio/best" --format-sort "abr")
fi

# Modo dj: WAV 44.1 kHz 16-bit (o FLAC). Re-codifica desde el mejor audio.
POST_ARGS=()
if [[ "$FORMAT" == "dj" ]]; then
  if [[ $DJ_FLAC -eq 1 ]]; then
    POST_ARGS=(-x --audio-format flac --postprocessor-args "ffmpeg:-ar 44100")
  else
    POST_ARGS=(-x --audio-format wav --postprocessor-args "ffmpeg:-ar 44100")
  fi
fi

n=0
while IFS= read -r line || [[ -n "$line" ]]; do
  line="${line%%$'\r'}"
  [[ -z "${line// }" ]] && continue
  url="${line##* - }"
  n=$((n+1))
  num=$(printf "%02d" "$n")
  echo ""
  echo ">>> [$num/28] $url"
  python -m yt_dlp \
    "${FORMAT_ARGS[@]}" \
    "${COOKIE_ARGS[@]}" \
    "${POST_ARGS[@]}" \
    --embed-metadata \
    --no-playlist \
    --no-overwrites \
    --retries 5 \
    --newline \
    -o "downloads/${num} - %(artist,creator,uploader,channel|Unknown)s - %(title)s.%(ext)s" \
    "$url" || echo "    !! fallo pista $num, sigo con la siguiente"
done < tracks.txt

# Setlist ordenado por numero (m3u con rutas relativas a esta carpeta)
shopt -s nullglob
{
  for f in downloads/*; do
    case "$f" in
      *.m4a|*.opus|*.webm|*.mp3|*.wav|*.flac) echo "$f" ;;
    esac
  done
} > setlist_2h.m3u

echo ""
echo "=== RESUMEN ==="
echo "archivos en downloads/: $(ls downloads | wc -l)"
echo "setlist: setlist_2h.m3u"
