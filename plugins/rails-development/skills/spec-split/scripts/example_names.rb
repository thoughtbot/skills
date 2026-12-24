# Prints the full description of every example in the given spec files or
# directories, sorted, from an RSpec dry run (nothing executes). Run it before the
# split and after, and diff the two outputs: a pure move changes no names.
#
#   ruby example_names.rb spec/path/file_spec.rb [more paths] > before.txt
#
# Also warns about duplicate full descriptions, which would hide a lost example.

require "json"
require "tmpdir"

abort "usage: example_names.rb PATH..." if ARGV.empty?

out = File.join(Dir.tmpdir, "example_names_#{Process.pid}.json")
system("bundle", "exec", "rspec", *ARGV, "--dry-run", "--format", "json", "--out", out,
  out: File::NULL, err: File::NULL)
abort "rspec dry run wrote no output" unless File.exist?(out)

report = JSON.parse(File.read(out))
File.delete(out)
if report.dig("summary", "errors_outside_of_examples_count").to_i.positive?
  abort "some specs did not load, so names are missing: #{report["summary_line"]}"
end
names = report["examples"].map { |example| example["full_description"] }.sort
warn report["summary_line"]
names.tally.select { |_, n| n > 1 }.each_key { |name| warn "duplicate: #{name}" }
puts names
