# Checks the GitHub workflows and prints one line per problem.
#
#   ruby workflow_check.rb order|actions|packages file...

require "yaml"

EXACT = /@\d+\.\d+\.\d+\z/

def steps(file)
  YAML.safe_load(File.read(file, encoding: "UTF-8"))["jobs"].flat_map { |_name, job| job["steps"] || [] }
end

# Packages passed to npx in a shell script, skipping npx's own flags.
def npx_packages(text)
  text.scan(/\bnpx\s+(?:-\S+\s+)*([^\s-]\S*)/).flatten
end

check, *files = ARGV
problems = []

case check
when "order"
  runs = steps(files.fetch(0)).map { |step| step["run"].to_s }
  npm = runs.index { |run| run =~ /\bnpm publish\b|publish\.sh npm\b/ }
  clawhub = runs.index { |run| run =~ /\bclawhub\S* publish\b|publish\.sh clawhub\b/ }
  tag = runs.index { |run| run =~ /\bgh release create\b/ }
  problems << "steps not found: npm=#{npm.inspect} clawhub=#{clawhub.inspect} tag=#{tag.inspect}" unless npm && clawhub && tag
  problems << "order is npm=#{npm} clawhub=#{clawhub} tag=#{tag}" if problems.empty? && !(npm < clawhub && clawhub < tag)
when "actions"
  uses = files.flat_map { |file| steps(file).map { |step| step["uses"] }.compact }
  problems << "no actions found" if uses.empty?
  uses.each { |use| problems << "not pinned to a SHA: #{use}" unless use =~ /@\h{40}\z/ }
when "packages"
  # Reads whole files, so shell scripts can be checked as well as workflows.
  texts = files.map { |file| File.read(file, encoding: "UTF-8") }
  packages = texts.flat_map { |text| npx_packages(text) }
  problems << "no npx packages found" if packages.empty?
  packages.each { |name| problems << "not an exact version: #{name}" unless name =~ EXACT }
  problems << "uses @latest" if texts.any? { |text| text.include?("@latest") }
else
  abort "unknown check: #{check}"
end

puts problems
exit problems.empty?
