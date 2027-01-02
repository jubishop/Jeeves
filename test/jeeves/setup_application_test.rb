require 'minitest/autorun'
require 'tmpdir'
require 'fileutils'
require 'open3'

# Verifies the dependency setup that bin/setup and new worktrees run, with a simulated Bundler.
class SetupApplicationTest < Minitest::Test
  ROOT = File.expand_path('../..', __dir__)

  def setup
    @workspace = Dir.mktmpdir('jeeves-setup-application-')
    @repo = File.join(@workspace, 'checkout')
    FileUtils.mkdir_p(File.join(@repo, 'bin'))
    FileUtils.cp(File.join(ROOT, 'bin/setup-application'), File.join(@repo, 'bin'), preserve: true)
    @tools = File.join(@workspace, 'tools')
    FileUtils.mkdir_p(@tools)
    bundle = File.join(@tools, 'bundle')
    File.write(bundle, <<~'SH')
      #!/bin/sh
      echo "$(pwd -P) $*" >> "$SETUP_EVENTS"
      case $1 in
        check) exit "$CHECK_EXIT" ;;
        install) exit "$INSTALL_EXIT" ;;
      esac
    SH
    File.chmod(0o755, bundle)
    @events = File.join(@workspace, 'events')
  end

  def teardown
    FileUtils.remove_entry(@workspace)
  end

  # Returns the exit status and the Bundler commands run from the checkout's root.
  def setup_application(check:, install: 0)
    env = { 'PATH' => "#{@tools}:/usr/bin:/bin", 'SETUP_EVENTS' => @events,
            'CHECK_EXIT' => check.to_s, 'INSTALL_EXIT' => install.to_s }
    # Start outside the checkout to prove the script runs from its own root.
    _output, _errors, status = Open3.capture3(env, File.join(@repo, 'bin/setup-application'), chdir: @workspace)
    [status.exitstatus, File.readlines(@events, chomp: true).map { |line| line.delete_prefix("#{File.realpath(@repo)} ") }]
  end

  def test_leaves_an_installed_bundle_alone
    assert_equal [0, ['check']], setup_application(check: 0)
  end

  def test_installs_missing_gems
    assert_equal [0, %w[check install]], setup_application(check: 1)
  end

  def test_install_failure_status_propagates
    assert_equal [17, %w[check install]], setup_application(check: 1, install: 17)
  end
end
