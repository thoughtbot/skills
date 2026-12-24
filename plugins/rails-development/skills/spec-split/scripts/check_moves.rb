# Checks that a split only moved lines: compares every line, ignoring leading
# whitespace, across the files before and after, and prints each line whose count
# changed (+ added, - removed). A pure move prints only the new files' wrappers,
# includes and blank lines.
#
#   ruby check_moves.rb BEFORE_FILE... -- AFTER_FILE...
#
# Save copies of the original files (git show HEAD:path > copy) before splitting.
# List every file that gained or lost lines on each side, including an existing
# file that received moved groups.

before, after = ARGV.slice_when { |a, _| a == "--" }.to_a
abort "usage: check_moves.rb BEFORE... -- AFTER..." if before.nil? || after.nil?
before.pop

count = ->(files) { files.flat_map { |f| File.readlines(f).map(&:strip) }.tally }
old, new = count.(before), count.(after)

changed = (old.keys | new.keys).sort.filter_map do |line|
  diff = new.fetch(line, 0) - old.fetch(line, 0)
  format("%+d  %s", diff, line.empty? ? "(blank)" : line) unless diff.zero?
end
puts changed.empty? ? "no lines changed" : changed
