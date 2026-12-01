# Cursor offset (0-based) after a paragraph motion over TEXT from CURSOR.  A
# paragraph ends at a blank line, as in Vim: forward goes to the next blank line
# after the cursor, or to the end; backward goes to the previous blank line before
# the cursor, or to the start.
function __motion_paragraph_target --argument-names direction text cursor
    set -l n (string length -- $text)
    set -l newlines
    for hit in (string match -r -a -n -- '\n' $text)
        set -a newlines (string split -- ' ' $hit)[1]
    end
    # A line is blank when it is empty: the first line when the text starts with a
    # newline (or is empty), and each line after a newline that is followed by
    # another newline or by the end of the text.
    set -l blanks
    if test $n -eq 0; or contains -- 1 $newlines
        set -a blanks 1
    end
    for j in $newlines
        set -l s (math $j + 1)
        if test $s -gt $n; or contains -- $s $newlines
            set -a blanks $s
        end
    end
    set -l p (math $cursor + 1)
    if test "$direction" = forward
        for s in $blanks
            if test $s -gt $p
                echo (math $s - 1)
                return 0
            end
        end
        echo $n
    else
        set -l found 0
        for s in $blanks
            if test $s -lt $p
                set found (math $s - 1)
            end
        end
        echo $found
    end
end
