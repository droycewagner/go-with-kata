require "test_helper"

class MessageBodyTest < ActionView::TestCase
  include GamesHelper

  setup do
    @game = Game.create!
    @game.play!("E5")
  end

  def answer(body, katago_moves: %w[C3 G7])
    @game.messages.create!(role: "claude", body: body, move_number: 1,
      data: { "kind" => "advice", "color" => "white", "katago_moves" => katago_moves })
  end

  test "KataGo's moves become buttons that play them; other coordinates stay text" do
    html = message_body_with_moves(answer("Play C3, not D5; G7 also works."), @game)

    buttons = Nokogiri::HTML(html).css("button.inline-move")
    assert_equal %w[C3 G7], buttons.map { |b| b.text.strip }
    assert buttons.all? { |b| b.at_css(".stone-icon.stone--white") }
    assert_equal %w[C3 G7], buttons.map { |b| b["data-board-preview"] } # the board shows the stone on hover
    assert_includes html, "not D5;"
    assert_includes html, %(action="#{game_moves_path(@game)}")
    assert_match %r{\A<div>Play <form}, html # a <p> would be closed by the form
  end

  test "Claude's text is escaped" do
    html = message_body_with_moves(answer("C3 <b>now</b>"), @game)

    assert_includes html, "&lt;b&gt;now&lt;/b&gt;"
  end

  test "no buttons once the position has changed" do
    message = answer("Play C3.")
    @game.play!("C3")

    assert_equal "<p>Play C3.</p>", message_body_with_moves(message, @game)
  end

  test "answers without KataGo's moves are plain paragraphs" do
    html = message_body_with_moves(answer("Play C3.\n\nOr G7.", katago_moves: []), @game)

    assert_equal "<p>Play C3.</p>\n\n<p>Or G7.</p>", html
  end

  test "without buttons, Claude's text is still plain text: escaped, nothing dropped" do
    html = message_body_with_moves(answer("Play C3 <b>now</b>; x<y and <D4> here", katago_moves: []), @game)

    assert_includes html, "Play C3 &lt;b&gt;now&lt;/b&gt;; x&lt;y and &lt;D4&gt; here"
  end

  test "while a turn is under way, as when Claude is still writing, the buttons show but are disabled" do
    message = answer("Play C3.")
    @game.chat!("And now?") # Claude holds the turn while it replies

    buttons = Nokogiri::HTML(message_body_with_moves(message, @game)).css("button.inline-move")
    assert_equal [ "C3" ], buttons.map { |b| b.text.strip }
    assert buttons.all? { |b| b.has_attribute?("disabled") }
  end

  test "no move buttons while it's KataGo's turn" do
    @game.update!(white_player: "katago")

    assert_not_includes message_body_with_moves(answer("Play C3."), @game), "<button"
  end
end
