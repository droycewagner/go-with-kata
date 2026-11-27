require "test_helper"

class ThemesControllerTest < ActionDispatch::IntegrationTest
  test "choosing a theme remembers it and puts it on the page" do
    get root_path
    assert_select "html:not([data-theme])" # follows the system setting

    patch theme_path, params: { theme: "dark" }, headers: { "HTTP_REFERER" => root_url }
    assert_redirected_to root_url
    follow_redirect!
    assert_select "html[data-theme=dark]"
  end

  test "rejects unknown themes" do
    patch theme_path, params: { theme: "sepia" }

    assert_response :bad_request
  end

  test "the banner has both toggle buttons, submitting without Turbo" do
    get root_path

    assert_select "header.topbar form[action=?][data-turbo=false]", theme_path do
      assert_select "button[name=theme][value=dark] svg"
      assert_select "button[name=theme][value=light] svg"
    end
  end
end
