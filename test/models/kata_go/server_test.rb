require "test_helper"

class KataGo::ServerTest < ActiveSupport::TestCase
  def query(size = 9) = KataGo::Engine.query(board_size: size, komi: 6.5, moves: [], max_visits: 1)

  def ask(*queries) = KataGo::Engine.new.answers(queries.presence || [ query ])

  teardown { KataGo::Server.stop }

  test "keeps one process running across queries" do
    with_fake_katago("best") do
      assert_equal ask.first["pid"], ask.first["pid"]
    end
  end

  test "starts a new process if the running one died" do
    with_fake_katago("best") do
      pid = ask.first["pid"]
      Process.kill("KILL", pid)
      sleep 0.2

      assert_not_equal pid, ask.first["pid"]
    end
  end

  test "replaces the process when the command changes, stopping the old one" do
    with_fake_katago("best") do
      old_pid = ask.first["pid"]
      Rails.configuration.x.katago.command = [ RbConfig.ruby, Rails.root.join("test/support/fake_katago.rb").to_s, "score" ]

      assert ask.first.key?("ownership")
      sleep 0.2
      assert_raises(Errno::ESRCH) { Process.kill(0, old_pid) }
    end
  end

  test "a large batch doesn't deadlock" do
    with_fake_katago("best") do
      queries = Array.new(2_000) { |i| query([ 5, 7, 9, 13, 19 ][i % 5]) }

      assert_equal 2_000, KataGo::Engine.new.answers(queries, timeout: 30.seconds).size
    end
  end

  test "a process that inherited the server doesn't stop it" do
    with_fake_katago("best") do
      pid = ask.first["pid"]
      fork_pid = fork { KataGo::Server.stop; exit!(0) }
      Process.wait(fork_pid)

      assert_equal pid, ask.first["pid"]
    end
  end

  test "answers queries from several threads, each with its own answer" do
    with_fake_katago("best") do
      sizes = [ 5, 7, 9, 13, 19 ]
      answers = sizes.map { |size| Thread.new { ask(query(size)).first } }.map(&:value)

      assert_equal sizes, answers.map { |a| a["query"]["boardXSize"] }
      assert_equal 1, answers.pluck("pid").uniq.size
    end
  end

  test "other waiting queries learn that a timeout restarted KataGo" do
    with_fake_katago("slow") do
      waiting = Thread.new { KataGo::Engine.new.answers([ query ], timeout: 10.seconds) rescue $! }
      sleep 0.3
      assert_raises(KataGo::Failed) { KataGo::Engine.new.answers([ query ], timeout: 0.5.seconds) }

      assert_match(/restarted/, waiting.value.message)
    end
  end

  test "recovers after a timeout" do
    with_fake_katago("slow", timeout: 0.5.seconds) do
      assert_raises(KataGo::Failed, match: /didn't answer/) { ask }
    end
    assert with_fake_katago("best") { ask.first["moveInfos"] }
  end
end
