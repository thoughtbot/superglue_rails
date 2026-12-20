require "test_helper"
require "minitest/mock"

class SsrJsxController < JsxController
  cattr_accessor :ssr_context_calls, default: 0

  ssr_context do
    SsrJsxController.ssr_context_calls += 1
    :fake_ssr_context
  end
end

class SsrTest < ActionController::TestCase
  tests SsrJsxController

  setup do
    SsrJsxController.ssr_context_calls = 0
  end

  test "a full page load is server rendered" do
    Humid.stub(:render, "<p>server rendered</p>") do
      get :valid_pair
    end

    assert_response 200
    assert_equal 1, SsrJsxController.ssr_context_calls
    assert_equal "1", @response.headers["X-Superglue-SSR"]
    assert_includes @response.body, "<p>server rendered</p>"
  end

  test "a Turbo request skips server rendering" do
    @request.headers["X-Turbo-Request-Id"] = "7a1b2c3d"

    Humid.stub(:render, "<p>server rendered</p>") do
      get :valid_pair
    end

    assert_response 200
    assert_equal 0, SsrJsxController.ssr_context_calls
    assert_nil @response.headers["X-Superglue-SSR"]
    assert_not_includes @response.body, "<p>server rendered</p>"
  end

  test "a JSON request (visit or remote) never server renders" do
    Humid.stub(:render, "<p>server rendered</p>") do
      get :valid_pair, format: :json
    end

    assert_response 200
    assert_equal "application/json", @response.media_type
    assert_equal 0, SsrJsxController.ssr_context_calls
    assert_nil @response.headers["X-Superglue-SSR"]
  end
end
