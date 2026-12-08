# ===
# This is a simple bash library for logging.
#
# Usage:
#   source /path/to/logger.sh
#   log_info "My informative message."
# ===

# ===
# Include Guard
#
# The Include Guard (IG) works as follows:
#   1) Check if the IG variable for this file already exists.
#   2) If yes, just return.
#      If no, declare the IG variable and proceed.
#
# The idea is inpired by C/C++ Include Guards.
#
# IG Variable:
#   The IG variable is composed of two parts:
#     1) The prefix gives some information about the file.
#        _LIB_EMX_LOGGING__ means it's the logging library from the emx collection.
#     2) The second part is the hash of the absolute path to the file.
#
# Note:
#   The include guard only checks the file path, so when you copy the file and include it from two
#   different paths it will not prevent the second include from running again.
# ===
[[ -v _LIB_EMX_LOGGING__"$(realpath "${BASH_SOURCE[0]}" | sha256sum | awk '{ print $1 }')" ]] && return
declare -r _LIB_EMX_LOGGING__"$(realpath "${BASH_SOURCE[0]}" | sha256sum | awk '{ print $1 }')"=


# ===
# Internal Variables
# ===

# Reset Code
declare -r _LIB_EMX_LOGGING__NC='\e[0m'

# Log Level Colors
declare _LIB_EMX_LOGGING__CLR_DEBUG='\e[38;5;244m'   # Muted Gray
declare _LIB_EMX_LOGGING__CLR_INFO='\e[38;5;39m'     # Bright Cyan
declare _LIB_EMX_LOGGING__CLR_WARN='\e[38;5;214m'    # Orange/Yellow
declare _LIB_EMX_LOGGING__CLR_ERROR='\e[38;5;160m'   # Red
declare _LIB_EMX_LOGGING__CLR_FATAL='\e[1;38;5;196m' # Bold + Bright Red

# Logging Settings
declare _LIB_EMX_LOGGING__NO_COLOR='0'
declare _LIB_EMX_LOGGING__FORMAT='{time} [{level}] {file}:{line} ({func}) {msg}'
declare _LIB_EMX_LOGGING__TIME_FORMAT='%F %T'
declare _LIB_EMX_LOGGING__FILE=


# ===
# Config
# ===

logconf_enable_colors() {
    # Enables colors for terminal output.

    _LIB_EMX_LOGGING__NO_COLOR='0'
}

logconf_disable_colors() {
    # Disables colors for terminal output.

    _LIB_EMX_LOGGING__NO_COLOR='1'
}

logconf_set_format() {
    # Set logging format.
    #
    # Usage:
    #   logconf_set_format FORMAT
    #
    # Args:
    #   FORMAT - The format string used for logging.
    #
    # The format string can contain the following placeholders:
    #   {time}  The current datetime (use logconf_set_time_format to change the datetime format)
    #   {level} The log level (DEBUG, INFO, ...)
    #   {file}  The file where the log function was called from
    #   {line}  The line number where the log function was called from
    #   {func}  The function name from wich the log function was called from
    #   {msg}   The message that was given to the log function

    if (( $# != 1 )); then
        log_error "Expected exactly 1 argument, but got $#"
        return 1
    fi

    local -r format="$1"
    _LIB_EMX_LOGGING__FORMAT="$format"
}

logconf_set_time_format() {
    # Set the time format for logging.
    #
    # Usage:
    #   logconf_set_time_format FORMAT
    #
    # Args:
    #   FORMAT - The format string used for the time field in logs.
    #
    # The log function uses `printf $(FORMAT)T -1` to get the current time.
    # See strftime(3) for formatting options.

    if (( $# != 1 )); then
        log_error "Expected exactly 1 argument, but got $#"
        return 1
    fi

    local -r format="$1"

    if printf "%($format)T" -1 &>/dev/null; then
        _LIB_EMX_LOGGING__TIME_FORMAT="$format"
    else
        log_error "Failed to set the new time format: $format"
        return 1
    fi
}

logconf_set_logfile() {
    # Set logfile path.
    #
    # Usage:
    #   logconf_set_logfile LOGFILE_PATH

    if (( $# != 1 )); then
        log_error "Expected exactly 1 argument, but got $#"
        return 1
    fi

    local -r logfile="$1"

    if realpath "$logfile" &>/dev/null; then 
        _LIB_EMX_LOGGING__FILE="$(realpath "$logfile")"
    else
        log_error "Failed to set log file to path ${logfile}"
        return 1
    fi
}


# ===
# Basic Utils
# ===

_LIB_EMX_LOGGING__func_name() {
    if (( $# != 1 )); then
        log ERROR "Expected 1 positional arguments, but got $#"
        return 1
    fi

    # add 1 to compensate the current stack frame
    local -ri depth=$(($1 + 1))

    if (( depth + 1 < ${#FUNCNAME[@]} )); then
        printf "${FUNCNAME[depth]}"
    else
        # set func to *global to indecate it is in global space and not in a function
        printf '*global'
    fi
}


# ===
# Traceback Functions
# ===


_LIB_EMX_LOGGING__line_of_file() {
    # Get line from file.
    #
    # Usage:
    #   _LIB_EMX_LOGGING__line_of_file FILE LINE_NUMBER

    if (( $# != 2 )); then
        log ERROR "Expected 2 positional arguments, but got $#"
        return 1
    fi

    local -r file="$1"
    local -ri line_nr="$2"
    local -a lines
    local line

    if [[ ! -r $file ]]; then
        log ERROR "Cannot access file $file"
        return 1
    fi

    if (( $line_nr <= 0 )); then
        log ERROR "Expected line number greater then 0 (got $line_nr)"
        return 1
    fi

    # get line
    mapfile -t -s "$((line_nr - 1))" -n 1 lines < "$file"
    line="${lines[0]}"
    
    # remove leading spaces
    line="${line#"${line%%[![:space:]]*}"}"

    printf '%s' "$line"
}

traceback() {
    # Print call stack traceback
    #
    # Usage:
    #   traceback [-d DEPTH] [-s SKIP]
    #
    # Args:
    #   -d DEPTH    Max depth of the traceback
    #   -s SKIP     Skip latest frames
    #   -i INDENT   Indent output

    local -i depth=${#FUNCNAME[@]}
    local -i skip=0
    local -i indent=0
    local indent_str=

    local OPTIND opt OPTARG 
    while getopts ':d:s:i:' opt; do
        case "$opt" in
            d) depth="$OPTARG" ;;
            s) skip="$OPTARG" ;;
            i) indent="$OPTARG" ;;
            :) log ERROR "-$OPTARG requires an argument"; return 1 ;;
            \?) log ERROR "Invalid option -$OPTARG"; return 1 ;;
        esac
    done
    shift $((OPTIND - 1))   # remove parsed options; "$@" is now the remaining args

    printf -v indent_str "%${indent}s"

    local -i i="$(( depth - 1 + skip ))"
    if (( i > ${#FUNCNAME[@]} - 1 )); then
        i=$(( ${#FUNCNAME[@]} - 1 ))
    fi

    printf '%sTraceback (most recent call last):\n' "$indent_str"

    local func file line text
    for (( ; i >= skip; i-- )); do
        func="$(_LIB_EMX_LOGGING__func_name "$i")"
        file="${BASH_SOURCE[i]}"
        line="${BASH_LINENO[i-1]}"
        printf '%s  File "%s", line %s, in %s\n' "$indent_str" "$file" "$line" "$func"
        text=$(_LIB_EMX_LOGGING__line_of_file "$file" "$line")
        [[ -n $text ]] && printf '%s    %s\n' "$indent_str" "$text"
    done
}


# ===
# Log Functions
# ===

log() {
    # default values
    local -i depth=0
    local with_traceback='0'

    local OPTIND opt OPTARG 
    while getopts ':td:' opt; do
        case "$opt" in
            t) with_traceback='1' ;;
            d) depth=$OPTARG ;;
            :) log_error "-$OPTARG requires an argument"; return 1 ;;
            \?) log_error "Invalid option -$OPTARG"; return 1 ;;
        esac
    done
    shift $((OPTIND - 1))   # remove parsed options; "$@" is now the remaining args

    if (( $# < 2 )); then
        log_error "Expected at least two positional arguments, but got $#"
        return 1
    fi

    # set variables for log string
    local level="$1"; shift
    local msg="$*"

    local file="${BASH_SOURCE[depth+1]##*/}"
    local line="${BASH_LINENO[depth]}"
    
    local func="$(_LIB_EMX_LOGGING__func_name "$((depth + 1))")"
    
    local time
    printf -v time "%(${_LIB_EMX_LOGGING__TIME_FORMAT})T" -1

    # build log string
    local logstr="${_LIB_EMX_LOGGING__FORMAT}"
    logstr="${logstr//'{time}'/"$time"}"
    logstr="${logstr//'{level}'/"$level"}"
    logstr="${logstr//'{file}'/"$file"}"
    logstr="${logstr//'{line}'/"$line"}"
    logstr="${logstr//'{func}'/"$func"}"
    logstr="${logstr//'{msg}'/"$msg"}"

    local tb=
    if [[ "$with_traceback" == 1 ]]; then
        printf -v tb '%s\n' "$(traceback -s "$((depth + 2))" -i 2)"
    fi

    # select color
    local color=''
    if [[ "${_LIB_EMX_LOGGING__NO_COLOR}" == "0" ]]; then
        case "$level" in
            DEBUG) color="${_LIB_EMX_LOGGING__CLR_DEBUG}" ;;
            INFO)  color="${_LIB_EMX_LOGGING__CLR_INFO}"  ;;
            WARN)  color="${_LIB_EMX_LOGGING__CLR_WARN}"  ;;
            ERROR) color="${_LIB_EMX_LOGGING__CLR_ERROR}" ;;
            FATAL) color="${_LIB_EMX_LOGGING__CLR_FATAL}" ;;
        esac
    fi
    
    # print log string to screen
    if [[ -n "$color" ]]; then
        printf "${color}%s${_LIB_EMX_LOGGING__NC}\n%s" "${logstr}" "${tb}" >&2
    else
        printf '%s\n%s' "${logstr}" "${tb}" >&2
    fi

    # write log string to log file
    if [[ -n "${_LIB_EMX_LOGGING__FILE}" ]]; then
        printf '%s\n%s' "${logstr}" "${tb}" >> "${_LIB_EMX_LOGGING__FILE}"
    fi
}

log_debug() { log -d  1 DEBUG "$@"; }
log_info()  { log -d  1 INFO  "$@"; }
log_warn()  { log -d  1 WARN  "$@"; }
log_error() { log -td 1 ERROR "$@"; }
log_fatal() { log -td 1 FATAL "$@"; }
