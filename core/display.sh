#!/bin/sh
# core/display.sh - the only process that prints while the plan is built.
#
# Started by build_plan (core/api.mk). The jobs never wait for it: each one
# writes one line to a pipe (core/display.mk) and goes on. So nothing here
# slows down the compilation, and no lock is needed.
#
# usage: display.sh <plan> <1: live, redraw in place> <events >ack
#   colors, in the environment: C_RESET C_TITLE C_DIM C_NAME C_BAR C_ERR
#
# Events. <n> is the line of the product in the plan:
#   step <n> <text>            one more file is compiled
#   link <n> <text>            a link starts
#   out  <n> <file>            what a command said, if anything
#   fail <n> <file> <source>   same, for the one that failed. Answered by a
#                              line on ack, once it is printed
#   end  <n>                   the product is done

plan=$1
live=$2

# ----- Products of the plan -----

# For product <n>: id_<n> (project), name_<n>, todo_<n> (files to compile),
# old_<n> (up to date), n_<n> (compiled), text_<n>, linked_<n>, pos_<n> (its
# place on the screen) and line_<n> (what is there).
# For all: w, r (width of the names, of the projects), all, olds, sum.
w=5 r=0 all=0 olds=0 sum=0 count=0 shown=0
while read -r id _ _ files todo _ _ unit name _; do
	count=$((count + 1))
	[ ${#name} -le $w ] || w=${#name}
	[ ${#id} -le $r ] || r=${#id}
	old=$((files - todo)) pos=
	all=$((all + todo)) olds=$((olds + old))
	# A built archive has nothing to show.
	if [ "$unit" != - ]; then shown=$((shown + 1)); pos=$shown; fi
	eval "id_$count=\$id name_$count=\$name todo_$count=$todo old_$count=$old"
	eval "n_$count=0 text_$count= linked_$count= pos_$count=$pos"
done < "$plan/order"

load() {
	eval "id=\$id_$1 name=\$name_$1 todo=\$todo_$1 old=\$old_$1"
	eval "n=\$n_$1 text=\$text_$1 linked=\$linked_$1 pos=\$pos_$1"
}

# Every line must fit on the screen to be redrawn in place.
if [ -n "$live" ]; then
	size=$( { stty size < /dev/tty; } 2>/dev/null)
	size=${size%% *}
	[ "${size:-0}" -eq 0 ] || [ $((shown + 1)) -lt "$size" ] || live=
	[ $shown -gt 0 ] || live=
fi

# ----- Lines -----
#
# Built without starting any process, then written at once.

# Pad $1 to $2 columns, into p.
left()  { p=$1; while [ ${#p} -lt "$2" ]; do p="$p "; done; }
right() { p=$1; while [ ${#p} -lt "$2" ]; do p=" $p"; done; }

# row <name> <color> <done> <total> <cached>   into line
row() {
	left "$1" $w; line="  $2$p$C_RESET  "
	if [ "$4" -gt 0 ]; then
		full=; while [ ${#full} -lt $(($3 * 20 / $4)) ]; do full="$full#"; done
		rest=; while [ $((${#full} + ${#rest})) -lt 20 ]; do rest="$rest-"; done
		right $(($3 * 100 / $4)) 3; line="$line[$C_BAR$full$C_RESET$rest] $p%  "
		right "$3" ${#all}; line="$line$p/"
		left "$4" ${#all}; line="$line$p"
	else
		left 'up to date' $((30 + 2 * ${#all})); line="$line$C_DIM$p$C_RESET"
	fi
	if [ $olds -gt 0 ]; then
		c=; [ "$5" = 0 ] || c="($5 cached)"
		left "$c" $((${#olds} + 9)); line="$line  $C_DIM$p$C_RESET"
	fi
}

# The line of product <n>, into line and line_<n>.
unit_row() {
	load "$1"
	row "$name" "$C_NAME" "$n" "$todo" "$old"
	if [ -n "$text" ]; then left "$id" $r; line="$line  in $p  $text"
	else line="$line  in $id"; fi
	eval "line_$1=\$line"
}

# One product and the total, over the old lines: erasing them first would
# flicker. The cursor stays on the total.
draw() {
	[ -n "$live" ] || return 0
	unit_row "$1"; first=$line up=$((shown - pos + 1))
	row total "$C_TITLE" $sum $all $olds
	printf '\033[?7l\r\033[%dA%s\033[K\r\033[%dB%s\033[K\033[?7h' $up "$first" $up "$line"
}

# Every line, from where the cursor is.
draw_all() {
	[ -n "$live" ] || return 0
	screen= i=0
	while [ $i -lt $count ]; do
		i=$((i + 1))
		eval "pos=\$pos_$i"
		[ -n "$pos" ] || continue
		unit_row $i
		screen="$screen$line
"
	done
	row total "$C_TITLE" $sum $all $olds
	printf '\033[?7l%s%s\033[?7h' "$screen" "$line"
}

# Move back over the lines and erase them.
erase() { [ -z "$live" ] || printf '\r\033[%dA\033[J' $shown; }

# ----- Events -----

draw_all
failed=
while read -r event k arg; do
	case $event in
	fail)
		[ -n "$failed" ] || erase
		failed=1
		load "$k"
		cat "${arg%% *}"
		printf '  %s\n' "${C_ERR}FAILED$C_RESET  $C_NAME$name$C_RESET  ${arg#* }  (in $id)"
		echo >&8
		;;
	esac
	# After a failure, the jobs that were running finish silently.
	[ -z "$failed" ] || continue
	case $event in
	step)
		sum=$((sum + 1))
		eval "n_$k=\$((n_$k + 1)) text_$k=\$arg"
		if [ -n "$live" ]; then draw "$k"; continue; fi
		load "$k"
		right $sum ${#all}; line="  [$p/$all] "
		right $((sum * 100 / all)) 3; line="$line$p%  "
		left "$name" $w
		printf '%s\n' "$line$C_NAME$p$C_RESET  $arg"
		;;
	link)
		eval "linked_$k=1 text_$k=\$arg"
		draw "$k"
		;;
	out)
		erase
		cat "$arg"
		draw_all
		;;
	end)
		load "$k"
		text=
		if [ "$todo" = 0 ] && [ -n "$linked" ]; then text="$C_DIM(linked again)$C_RESET"; fi
		eval "text_$k=\$text"
		if [ -n "$live" ]; then draw "$k"
		else unit_row "$k"; printf '%s\n' "$line"; fi
		;;
	esac
done
if [ -n "$live" ] && [ -z "$failed" ]; then echo; fi
