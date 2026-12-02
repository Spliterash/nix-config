# Bash/Zsh; ffmpeg + ffprobe. HDR requires zscale/tonemap.
# AMD AV1 only: 10 Mbit/s target, 14 Mbit/s peak, MP4 faststart.
ffmp4() (
    [ -z "${ZSH_VERSION-}" ] || emulate -L ksh
    _ffmp4_error() { printf 'ffmp4: %s\n' "$*" >&2; exit 2; }
    [ "$#" -gt 0 ] || _ffmp4_error 'INPUT [OUTPUT.mp4] [-b RATE] [-a N] [--fps N] [-d DEVICE] [-y]'
    local input="$1" output="" bitrate=10M track=1 optional='?' fps=60 overwrite=-n
    local device="${FFMP4_DEVICE:-/dev/dri/renderD128}"; shift
    local -a colors extra
    colors=(); extra=()
    case "${1-}" in ''|-*) ;; *) output="$1"; shift ;; esac
    while [ "$#" -gt 0 ]; do
        case "$1" in
            -y) overwrite=-y; shift; continue ;;
            --) shift; break ;;
            -b|-a|--fps|-d) [ "$#" -ge 2 ] && [ -n "$2" ] || _ffmp4_error "missing value for $1" ;;
            *) _ffmp4_error "unknown option: $1" ;;
        esac
        case "$1" in
            -b) bitrate="$2" ;;
            -a) track="$2"; optional="" ;; --fps) fps="$2" ;; -d) device="$2" ;;
        esac
        shift 2
    done
    while [ "$#" -gt 0 ]; do
        case "$1" in -ss|-t|-to|-af|-metadata) ;; *) _ffmp4_error 'after --: -ss, -t, -to, -af, -metadata only' ;; esac
        [ "$#" -ge 2 ] && [ -n "$2" ] || _ffmp4_error "missing value for $1"
        extra+=("$1" "$2"); shift 2
    done
    local integer='^[0-9]{1,6}$'
    [[ "$track" =~ $integer ]] && [[ "$fps" =~ $integer ]] || _ffmp4_error 'track/FPS must be positive integers'
    track=$((10#$track)); fps=$((10#$fps))
    (( track >= 1 && fps >= 1 && fps <= 60 )) || _ffmp4_error 'track starts at 1; FPS must be 1..60'
    case "$input" in /*) ;; *) input="$PWD/$input" ;; esac
    local stem="${input##*/}"
    case "$stem" in ?*.*) stem="${stem%.*}" ;; esac
    [ -n "$output" ] || output="${input%/*}/${stem}.ff.mp4"
    case "$output" in /*) ;; *) output="$PWD/$output" ;; esac
    case "$output" in *.[mM][pP]4) ;; *) _ffmp4_error 'output must end in .mp4' ;; esac
    [[ "$input" -ef "$output" ]] && _ffmp4_error 'input and output are the same file'
    local probe key value width="" height="" field_order="" dv_profile="" dv_bl_signal_compatibility_id=""
    local color_transfer="" color_primaries="" color_space="" color_range=""
    probe=$(ffprobe -v error -select_streams V:0 \
        -show_entries stream=width,height,field_order,color_transfer,color_primaries,color_space,color_range:stream_side_data=dv_profile,dv_bl_signal_compatibility_id \
        -of default=noprint_wrappers=1 "$input") || exit 1
    while IFS='=' read -r key value; do
        case "$key" in width|height|field_order|color_transfer|color_primaries|color_space|color_range|dv_profile|dv_bl_signal_compatibility_id) local "$key=$value" ;; esac
    done <<< "$probe"
    [ -n "$width" ] || _ffmp4_error 'no video stream found'
    if [ "$dv_profile" = 5 ] || { [ -n "$dv_profile" ] && [ "$dv_bl_signal_compatibility_id" = 0 ]; }; then
        _ffmp4_error 'this Dolby Vision profile needs a dedicated color conversion'
    fi
    # Square pixels and even dimensions; no dependency on scale:reset_sar.
    local ar='if(gt(sar,0),dar,iw/ih)'
    local mw="if(gte($ar,1),1920,1080)" mh="if(gte($ar,1),1080,1920)"
    local sw="max(2,trunc(min(ih*($ar),min($mw,($mh)*($ar)))/2)*2)"
    local sh="max(2,trunc(min(ih,min($mh,($mw)/($ar)))/2)*2)"
    local scale="scale=w='$sw':h='$sh':flags=lanczos" vf=""
    case "$field_order" in tt|bb|tb|bt) vf='bwdif=mode=send_field:parity=auto:deint=interlaced,' ;; esac
    case "$color_transfer" in
        smpte2084|arib-std-b67)
            local assumed=0
            case "$color_primaries" in ''|unknown|unspecified) color_primaries=bt2020; assumed=1 ;; esac
            case "$color_space" in ''|unknown|unspecified) color_space=bt2020nc; assumed=1 ;; esac
            case "$color_range" in tv|pc) ;; *) color_range=tv; assumed=1 ;; esac
            [ "$assumed" -eq 0 ] || printf '%s\n' 'ffmp4: missing HDR tags; assuming BT.2020/limited for missing fields' >&2
            vf+="setparams=range=$color_range:color_primaries=$color_primaries:color_trc=$color_transfer:colorspace=$color_space,"
            vf+="$scale,setsar=1,zscale=t=linear:npl=100,format=gbrpf32le,zscale=p=bt709,"
            vf+="tonemap=tonemap=hable:desat=2,zscale=t=bt709:m=bt709:r=tv:dither=error_diffusion,format=yuv420p,"
            colors=(-color_primaries:v bt709 -color_trc:v bt709 -colorspace:v bt709) ;;
        *) vf+="$scale:out_range=tv,setsar=1," ;;
    esac
    vf+="pad=w='max(iw,128)':h='max(ih,128)':x=-1:y=-1,format=nv12,sidedata=delete,hwupload"
    ffmpeg -hide_banner -nostdin "$overwrite" \
        -init_hw_device "vaapi=gpu:$device" -filter_hw_device gpu \
        -i "$input" -map 0:V:0 -map "0:a:$((track - 1))$optional" "${extra[@]}" \
        -map_metadata -1 -map_chapters -1 -vf "$vf" \
        -c:v av1_vaapi -profile:v main -rc_mode VBR \
        -b:v "$bitrate" -maxrate:v "($bitrate)*1.4" -bufsize:v "($bitrate)*2.8" \
        -fpsmax:v "$fps" -fps_mode:v cfr -g "$((fps * 2))" \
        -force_key_frames:v 'expr:gte(t,n_forced*2)' -color_range:v tv "${colors[@]}" \
        -c:a aac -profile:a aac_low -b:a 128k -ac 2 -ar 48000 \
        -movflags +faststart -f mp4 "$output"
)


tgmp4() {
  if [ "$#" -ne 1 ]; then
    printf '%s\n' 'Использование: tgmp4 ВИДЕО' >&2
    return 2
  fi

  local src="$1" stem
  case "$src" in /*) ;; *) src="$PWD/$src" ;; esac
  stem="$src"
  case "${src##*/}" in ?*.*) stem="${src%.*}" ;; esac

  ffmpeg -hide_banner -loglevel error -n -i "$src" -an \
    -vf 'scale=trunc(iw/2)*2:trunc(ih/2)*2' \
    -c:v libx264 -pix_fmt yuv420p -movflags +faststart "${stem}_tg.mp4"
}

# Скачивание аудио в текущий каталог и конвертация в опус с центральной квадратной обрезкой обложки
# PNG перед обрезкой исключает повторное сжатие с потерями, особенно WebP с JPEG-параметрами качества.
alias yta='yt-dlp \
--embed-thumbnail \
--convert-thumbnails png \
--exec "before_dl:python3 \"${XDG_CONFIG_HOME:-$HOME/.config}/shell/yta-cover.py\" %(thumbnails.-1.filepath|)q" \
--embed-metadata \
--embed-chapters \
--extract-audio \
--audio-format opus \
--audio-quality 10 \
--trim-filenames 248 \
--output "%(track,title,track_id)s - [%(id)s].%(ext)s"'