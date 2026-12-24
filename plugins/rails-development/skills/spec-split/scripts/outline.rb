# Outlines an RSpec file for splitting: each group with its line range and size,
# how many examples sit directly in it, the setup it declares (let, subject, hooks),
# and which groups use each helper the file defines.
#
#   ruby outline.rb spec/path/file_spec.rb [max depth, default 3]
#
# Groups: describe, context, feature, example_group (with f/x prefixes),
# shared_examples, shared_examples_for, shared_context. Examples: it, specify,
# example, scenario, its (with f/x prefixes). Helpers: def, let, let!, subject,
# given, given!, and shared groups (used by it_behaves_like, include_examples,
# include_context, it_should_behave_like).
#
# A group runs from its line to the next `end` at the same indent, so sizes don't
# include loose examples that happen to follow it. Single-line groups ({ }) are
# skipped. A use inside another helper's body counts where that helper sits.

GROUP = /\A(\s*)(?:RSpec\.)?(?:[fx]?(?:describe|context|feature)|example_group|shared_examples(?:_for)?|shared_context)\b[ (]/
EXAMPLE = /\A\s*[fx]?(?:it|specify|example|scenario|its)\b[ ({]/
SETUP = /\A\s*(?:let!?|subject!?|given!?|before|after|around|background|prepend_before|append_before)\b/
HELPER = /\A\s*(?:def\s+(?:self\.)?([a-z_]\w*[?!]?)|(?:let|given)!?\(:(\w+[?!]?)\)|subject!?\(:(\w+)\))/
SHARED = /\A\s*(?:RSpec\.)?(?:shared_examples(?:_for)?|shared_context)\s*\(?\s*["'](.+?)["']/
SHARED_USE = /\b(?:it_behaves_like|it_should_behave_like|include_examples|include_context)\s*\(?\s*["'](.+?)["']/

path, max_depth = ARGV[0], (ARGV[1] || 3).to_i
abort "usage: outline.rb SPEC_FILE [max depth]" unless path && File.exist?(path)
lines = File.readlines(path)

groups = lines.each_with_index.filter_map do |line, i|
  next unless (match = line.match(GROUP))

  last = (i + 1...lines.size).find { |j| lines[j].match?(/\A#{match[1]}end\b/) }
  next unless last

  { first: i + 1, last: last + 1, title: line.strip.sub(/ do\z/, "") }
end
groups.each { |g| g[:depth] = groups.count { |o| o[:first] < g[:first] && o[:last] >= g[:last] } }

enclosing = lambda do |n, depth_limit|
  groups.select { |g| g[:depth] <= depth_limit && g[:first] <= n && n <= g[:last] }.max_by { |g| g[:depth] }
end
# The listed group a line falls in, for the helper map.
innermost = ->(n) { enclosing.(n, max_depth) }
# The group a line is directly in, at any depth, for counting examples and setup.
directly_in = ->(n) { enclosing.(n, Float::INFINITY) }
title_of = ->(group) { group ? group[:title] : "(file level)" }

puts "#{path}: #{lines.size} lines\n\nGroups (lines, first-last, title)"
groups.select { |g| g[:depth] <= max_depth }.each do |g|
  own = ->(pattern) {
    (g[:first]...g[:last]).select { |n| lines[n - 1].match?(pattern) && directly_in.(n).equal?(g) }
  }
  examples = own.(EXAMPLE).size
  setup = own.(SETUP).map { |n| "#{lines[n - 1].strip[/\A\w+!?(?:\(:\w+[?!]?\))?/]} :#{n}" }
  notes = []
  notes << "#{examples} examples directly in it" if examples.positive?
  notes << "setup: #{setup.join(", ")}" if setup.any?
  printf("%s%5d  %d-%d  %s%s\n", "  " * g[:depth], g[:last] - g[:first] + 1, g[:first], g[:last],
    g[:title][0, 90], notes.any? ? "  [#{notes.join("; ")}]" : "")
end

# A line with its string literals emptied, so a helper's name in an example's
# description doesn't count as a use. Interpolated uses ("#{name}") are missed.
without_strings = ->(line) { line.gsub(/"(?:[^"\\]|\\.)*"|'(?:[^'\\]|\\.)*'/, '""') }

puts "\nHelpers (defined at line, in group → groups that use it)"
report = lambda do |name, line_number, uses|
  printf("  %-32s :%-5d in %s\n", name, line_number, title_of.(innermost.(line_number))[0, 60])
  uses.map { |n| title_of.(innermost.(n)) }.tally.each do |title, count|
    printf("      %3d uses in %s\n", count, title[0, 80])
  end
end

lines.each_with_index do |line, i|
  if (match = line.match(HELPER))
    name = match.captures.compact.first
    uses = lines.each_index.select do |j|
      j != i && !lines[j].strip.start_with?("#") &&
        without_strings.(lines[j]).match?(/(?<![\w.:@])#{Regexp.escape(name)}(?![\w?!:])/)
    end
    report.(name, i + 1, uses.map { |j| j + 1 })
  elsif (match = line.match(SHARED))
    uses = lines.each_index.select { |j| lines[j][SHARED_USE, 1] == match[1] }
    report.(%("#{match[1]}" (shared group)), i + 1, uses.map { |j| j + 1 })
  end
end
