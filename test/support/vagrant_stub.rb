# Evaluates a Vagrantfile against a stub of the Vagrant DSL and prints the
# resulting settings, one per line. Needs neither Vagrant nor a VM.
#
#   ruby vagrant_stub.rb path/to/Vagrantfile
#
#   vm.box=bento/ubuntu-24.04
#   ssh.forward_agent=false
#   folder /project type=rsync disabled=false
#   provision setup env.GO_VERSION=1.2.3
#
# Only settings the Vagrantfile assigns are printed.

class Settings
  attr_reader :values

  def initialize
    @values = {}
  end

  def method_missing(name, *args)
    @values[name.to_s.chomp("=")] = args.first if name.to_s.end_with?("=")
  end

  def respond_to_missing?(*)
    true
  end
end

class VMSettings < Settings
  attr_reader :folders, :provisioners

  def initialize
    super
    @folders = {}
    @provisioners = []
  end

  def provider(_name)
    yield Settings.new if block_given?
  end

  def synced_folder(_host, guest, options = {})
    @folders[guest] = options
  end

  def provision(name, options = {})
    settings = Settings.new
    options.each { |key, value| settings.values[key.to_s] = value }
    yield settings if block_given?
    @provisioners << [name, settings.values]
  end
end

class StubConfig
  attr_reader :vm, :ssh

  def initialize
    @vm = VMSettings.new
    @ssh = Settings.new
  end
end

module Vagrant
  CONFIG = StubConfig.new

  def self.configure(_version)
    yield CONFIG
  end
end

# Vagrantfiles may print; keep that out of the settings listing.
real_stdout = $stdout
$stdout = $stderr
load File.expand_path(ARGV.fetch(0))
$stdout = real_stdout

vm = Vagrant::CONFIG.vm
vm.values.each { |key, value| puts "vm.#{key}=#{value}" }
Vagrant::CONFIG.ssh.values.each { |key, value| puts "ssh.#{key}=#{value}" }
vm.folders.each do |guest, options|
  puts "folder #{guest} type=#{options[:type]} disabled=#{options[:disabled] ? true : false}"
end
vm.provisioners.each do |name, values|
  (values["env"] || {}).each { |key, value| puts "provision #{name} env.#{key}=#{value}" }
end
