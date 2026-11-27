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
end
