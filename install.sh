#!/bin/sh
# Install the skills in this repo into Claude Code, all or a selection.
#
# Usage: ./install.sh                     pick from a menu
#        ./install.sh <skill>...          add these skills
#        ./install.sh --remove <skill>... unlink these skills
#        ./install.sh --all               install every skill
#        ./install.sh --list              show what is installed, changing nothing
#
# A skill is a directory in this repo that contains a SKILL.md, and is installed
# as a symlink to it. A `requires:` line in its frontmatter names the skills it
# needs. Only symlinks that point into this repo are ever removed, including
# stale ones left behind by renamed or deleted skills.
#
# Without a terminal, no arguments means: refresh what is installed, or install
# everything if nothing is.
# Override the target with CLAUDE_SKILLS_DIR (default: ~/.claude/skills).

set -eu

repo=$(cd "$(dirname "$0")" && pwd -P)
target=${CLAUDE_SKILLS_DIR:-"$HOME/.claude/skills"}

die() {
	echo "$*" >&2
	exit 1
}

usage() {
	die "usage: install.sh [--all | --list | --remove <skill>... | <skill>...]"
}

has() {
	case " $1 " in
		*" $2 "*) return 0 ;;
	esac
	return 1
}

requires() {
	awk '
		NR == 1 { if ($0 !~ /^---\r?$/) exit; next }
		/^---\r?$/ { exit }
		/^requires:/ { sub(/^requires:/, ""); gsub(/[,\r]/, " "); print; exit }
	' "$repo/$1/SKILL.md"
}

# The skills among $2 that directly require $1.
needers() {
	found=
	for other in $2; do
		if has "$(requires "$other")" "$1"; then
			found="$found${found:+, }$other"
		fi
	done
	echo "$found"
}

link_dest() {
	dest=$(readlink "$1")
	case $dest in
		/*) ;;
		*) dest="$target/$dest" ;;
	esac
	echo "${dest%/}"
}

into_repo() {
	[ -L "$1" ] || return 1
	case $(link_dest "$1") in
		"$repo" | "$repo"/*) return 0 ;;
	esac
	return 1
}

# none, ok, stale (ours, but pointing at the wrong place) or blocked (not ours).
state() {
	path="$target/$1"
	if into_repo "$path"; then
		if [ "$(link_dest "$path")" = "$repo/$1" ]; then
			echo ok
		else
			echo stale
		fi
	elif [ -e "$path" ] || [ -L "$path" ]; then
		echo blocked
	else
		echo none
	fi
}

# Add to $desired everything its skills require.
add_requirements() {
	noted=
	changed=1
	while [ "$changed" = 1 ]; do
		changed=0
		for skill in $desired; do
			for dep in $(requires "$skill"); do
				has "$skills" "$dep" || die "$skill requires unknown skill $dep"
				if has "$desired" "$dep"; then
					continue
				fi
				if [ "$(state "$dep")" = blocked ]; then
					has "$noted" "$dep" ||
						echo "note: $skill needs $dep; leaving what is already at $target/$dep"
					noted="$noted $dep"
					continue
				fi
				echo "adding $dep: $skill needs it"
				desired="$desired $dep"
				changed=1
			done
		done
	done
}

show() {
	number=0
	for skill in $skills; do
		number=$((number + 1))
		mark='[ ]'
		note=
		deps=$(requires "$skill" | awk '{ $1 = $1; gsub(/ /, ", "); print }')
		[ -z "$deps" ] || note="needs $deps"
		if has "$desired" "$skill"; then
			mark='[x]'
		fi
		if [ "$(state "$skill")" = blocked ]; then
			mark=' - '
			note="blocked: something not from this repo is already there"
		fi
		if [ "$1" = numbered ]; then
			printf '  %2d %s %-20s %s\n' "$number" "$mark" "$skill" "$note"
		else
			printf '  %s %-20s %s\n' "$mark" "$skill" "$note"
		fi
	done
}

# Apply one line of menu input to $desired.
toggle() {
	before=$desired
	picked=
	for token in $1; do
		case $token in
			a)
				desired=
				for skill in $skills; do
					[ "$(state "$skill")" = blocked ] || desired="$desired $skill"
				done
				picked=
				continue
				;;
			n)
				desired=
				picked=
				continue
				;;
			*[!0-9-]* | -* | *- | *-*-*)
				echo "not understood: $token"
				desired=$before
				return
				;;
		esac
		first=${token%-*}
		last=${token#*-}
		if [ "$first" -lt 1 ] || [ "$last" -gt "$total" ] || [ "$first" -gt "$last" ]; then
			echo "out of range: $token"
			desired=$before
			return
		fi
		number=0
		for skill in $skills; do
			number=$((number + 1))
			if [ "$number" -ge "$first" ] && [ "$number" -le "$last" ]; then
				picked="$picked $skill"
			fi
		done
	done

	for skill in $picked; do
		if [ "$(state "$skill")" = blocked ]; then
			echo "cannot select $skill: $target/$skill is not from this repo"
		elif has "$desired" "$skill"; then
			kept=
			for other in $desired; do
				[ "$other" = "$skill" ] || kept="$kept $other"
			done
			desired=$kept
		else
			desired="$desired $skill"
		fi
	done

	for skill in $before; do
		has "$desired" "$skill" && continue
		by=$(needers "$skill" "$desired")
		if [ -n "$by" ]; then
			echo "keeping $skill: needed by $by"
			desired="$desired $skill"
		fi
	done
	add_requirements
}

mode=
names=
for arg in "$@"; do
	case $arg in
		--all | --list | --remove)
			[ -z "$mode" ] || usage
			mode=${arg#--}
			;;
		-*) usage ;;
		*) names="$names ${arg%/}" ;;
	esac
done
case $mode in
	all | list) [ -z "$names" ] || usage ;;
	remove) [ -n "$names" ] || usage ;;
	'') [ -z "$names" ] || mode=add ;;
esac

skills=
total=0
for file in "$repo"/*/SKILL.md; do
	[ -f "$file" ] || continue
	skills="$skills $(basename "$(dirname "$file")")"
	total=$((total + 1))
done
for name in $names; do
	has "$skills" "$name" || die "unknown skill: $name (available:$skills)"
done

installed=
available=
for skill in $skills; do
	case $(state "$skill") in
		ok | stale) installed="$installed $skill" ;;
	esac
	[ "$(state "$skill")" = blocked ] || available="$available $skill"
done

any_link=0
for link in "$target"/* "$target"/.[!.]*; do
	if into_repo "$link"; then
		any_link=1
	fi
done

desired=$installed
case $mode in
	list)
		echo "Skills -> $target"
		echo
		show plain
		exit 0
		;;
	all)
		desired=$available
		for skill in $skills; do
			has "$available" "$skill" ||
				echo "skipped $skill: $target/$skill already exists and is not from this repo" >&2
		done
		;;
	add)
		for name in $names; do
			if ! has "$available" "$name"; then
				echo "skipped $name: $target/$name already exists and is not from this repo" >&2
			elif ! has "$desired" "$name"; then
				desired="$desired $name"
			fi
		done
		;;
	remove)
		desired=
		for skill in $installed; do
			has "$names" "$skill" || desired="$desired $skill"
		done
		for name in $names; do
			if ! has "$installed" "$name"; then
				echo "$name is not installed from this repo"
				continue
			fi
			by=$(needers "$name" "$desired")
			[ -z "$by" ] || die "cannot remove $name: needed by $by. Nothing changed."
		done
		;;
	'')
		[ "$any_link" = 1 ] || desired=$available
		if [ -t 0 ]; then
			add_requirements
			echo "Skills -> $target"
			while :; do
				echo
				show numbered
				echo
				echo 'Toggle by number or range (3 7-8), a = all, n = none,'
				echo 'Enter = apply, q = quit without changes'
				printf '> '
				if ! read -r line; then
					line=q
				fi
				line=$(printf '%s' "$line" | tr ',\r' '  ' | awk '{ $1 = $1; print }')
				case $line in
					'') break ;;
					q)
						echo "nothing changed"
						exit 0
						;;
				esac
				set -f
				toggle "$line"
				set +f
			done
		fi
		;;
esac
add_requirements

mkdir -p "$target"

for link in "$target"/* "$target"/.[!.]*; do
	into_repo "$link" || continue
	name=$(basename "$link")
	if ! has "$desired" "$name"; then
		rm "$link"
		echo "unlinked $name"
	fi
done

count=0
for skill in $skills; do
	has "$desired" "$skill" || continue
	case $(state "$skill") in
		none)
			ln -s "$repo/$skill" "$target/$skill"
			echo "linked $skill"
			;;
		stale)
			rm "$target/$skill"
			ln -s "$repo/$skill" "$target/$skill"
			echo "relinked $skill"
			;;
		blocked) continue ;;
	esac
	count=$((count + 1))
done
echo "$count installed"
