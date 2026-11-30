#!/bin/bash
# =====================================================================
# password_tester.sh — syllabus topic: "Shell Scripting and Security —
# Password Tester" (Module III).
#
# Asks the user for a password (without echoing it to the screen) and
# checks it against basic strength rules. This is a standalone,
# self-contained module — run it on its own:
#       ./extras/password_tester.sh
# =====================================================================

echo "=== ShellGuard Password Strength Tester ==="

# read -s -p  : -s = silent (don't show what's typed), -p = show a prompt
read -s -p "Enter a password to test: " password
echo    # move to a new line, since -s suppressed the Enter key's newline

score=0
feedback=()

# ${#password}  = the LENGTH of the string stored in $password
length=${#password}
if (( length >= 12 )); then
    score=$((score + 2)); feedback+=("Good length (12+ characters)")
elif (( length >= 8 )); then
    score=$((score + 1)); feedback+=("Acceptable length (8-11 characters)")
else
    feedback+=("Too short (under 8 characters) — weak")
fi

# [[ $password =~ PATTERN ]]  checks the string against a regex pattern.
# [A-Z] = any uppercase letter, [a-z] = lowercase, [0-9] = digit,
# [^a-zA-Z0-9] = any character that is NOT a letter or digit (a symbol).
if [[ "$password" =~ [A-Z] ]]; then
    score=$((score + 1)); feedback+=("Contains an uppercase letter")
else
    feedback+=("No uppercase letter")
fi

if [[ "$password" =~ [a-z] ]]; then
    score=$((score + 1)); feedback+=("Contains a lowercase letter")
else
    feedback+=("No lowercase letter")
fi

if [[ "$password" =~ [0-9] ]]; then
    score=$((score + 1)); feedback+=("Contains a digit")
else
    feedback+=("No digit")
fi

if [[ "$password" =~ [^a-zA-Z0-9] ]]; then
    score=$((score + 1)); feedback+=("Contains a special character")
else
    feedback+=("No special character (!@#\$%... etc.)")
fi

echo
echo "--- Results ---"
# "${feedback[@]}" loops over every item stored in the feedback array
for line in "${feedback[@]}"; do
    echo "  - $line"
done

echo
echo "Score: ${score} / 6"
if (( score >= 5 )); then
    echo "Verdict: STRONG password"
elif (( score >= 3 )); then
    echo "Verdict: MODERATE password — could be improved"
else
    echo "Verdict: WEAK password — easily guessable/crackable"
fi
