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
# Events:
#   unit <project> <product> <tool>   a product starts
#   step <text>                       one more file is compiled
#   link <text>                       a link starts
#   out  <file>                       what a command said, if anything
#   fail <file> <source>              same, for the one that failed. Answered
#                                     by a line on ack, once it is printed
#   end                               the product is done

plan=$1
live=$2

# ----- Numbers of the plan -----

# w, r: width of the names, of the projects. all, olds: files to compile,
# files up to date.
w=5 r=0 all=0 olds=0
while read -r id _ _ files todo _ _ _ label _; do
	[ ${#label} -le $w ] || w=${#label}
	[ ${#id} -le $r ] || r=${#id}
	all=$((all + todo))
	olds=$((olds + files - todo))
done < "$plan/order"

# The same for one product. base: files to compile before it, n: compiled.
find_unit() {
	base=0 n=0 linked=
	while read -r id _ _ files todo _ _ unit name tool; do
		[ "$id $unit $tool" != "$1" ] || break
		base=$((base + todo))
	done < "$plan/order"
	old=$((files - todo))
}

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

# The line of the product, with a text at the end, into line.
unit_row() {
	row "$name" "$C_NAME" $n "$todo" $old
	if [ -n "$1" ]; then left "$id" $r; line="$line  in $p  $1"
	else line="$line  in $id"; fi
}

# The two live lines, over the old ones: erasing them first would flicker.
draw() {
	unit_row "$1"; first=$line
	row total "$C_TITLE" $((base + n)) $all $olds
	printf '\033[?7l\r\033[A%s\033[K\r\033[B%s\033[K\033[?7h' "$first" "$line"
}

# Move back over the two live lines and erase them.
erase() { [ -z "$live" ] || printf '\r\033[A\033[J'; }

# ----- Events -----

failed=
while read -r event text; do
	case $event in
	fail)
		[ -n "$failed" ] || erase
		failed=1
		cat "${text%% *}"
		printf '  %s\n' "${C_ERR}FAILED$C_RESET  $C_NAME$name$C_RESET  ${text#* }  (in $id)"
		echo >&8
		;;
	esac
	# After a failure, the jobs that were running finish silently.
	[ -z "$failed" ] || continue
	case $event in
	unit)
		find_unit "$text"
		if [ -n "$live" ]; then echo; draw; fi
		;;
	step)
		n=$((n + 1))
		if [ -n "$live" ]; then draw "$text"; continue; fi
		right $((base + n)) ${#all}; line="  [$p/$all] "
		right $(((base + n) * 100 / all)) 3; line="$line$p%  "
		left "$name" $w
		printf '%s\n' "$line$C_NAME$p$C_RESET  $text"
		;;
	link)
		linked=1
		[ -z "$live" ] || draw "$text"
		;;
	out)
		erase
		cat "$text"
		if [ -n "$live" ]; then echo; draw; fi
		;;
	end)
		text=
		if [ "$todo" = 0 ] && [ -n "$linked" ]; then text="$C_DIM(linked again)$C_RESET"; fi
		if [ -n "$live" ]; then draw "$text"
		else unit_row "$text"; printf '%s\n' "$line"; fi
		;;
	esac
done
