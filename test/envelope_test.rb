require "test_helper"

class TurboEnvelopeController < ApplicationController
  append_view_path "test/views"

  layout "layouts/turbo_application"

  def page
  end

  def plain
  end

  def create
    render :page, status: :unprocessable_entity
  end
end

class EnvelopeTest < ActionController::TestCase
  tests TurboEnvelopeController

  ENVELOPE = %r{<script type="application/json" id="__SUPERGLUE_PAGE__"[^>]*>(.*?)</script>}m
  SCRIPT_TAG = %r{<script type="application/json" id="__SUPERGLUE_PAGE__"[^>]*>}

  setup do
    @routes = ActionDispatch::Routing::RouteSet.new.tap do |routes|
      routes.draw do
        get "page", to: "turbo_envelope#page"
        get "plain", to: "turbo_envelope#plain"
        post "page", to: "turbo_envelope#create"
      end
    end
  end

  test "a Superglue page carries its JSON in a body script" do
    get :page

    page = JSON.parse(@response.body[ENVELOPE, 1])

    assert_response 200
    assert_equal "</script><!-- john", page.dig("data", "author")
    assert_includes @response.body, %(<div id="app">)
    assert_includes @response.body, %(<meta name="turbo-cache-control" content="no-preview">)
  end

  test "the script can't be closed early" do
    get :page

    script = @response.body[ENVELOPE, 1]

    refute_includes script, "</"
    refute_includes script, "<!--"
  end

  test "the page's title reaches <title>" do
    get :page

    assert_includes @response.body, "<title>Hi &lt;/script&gt;&lt;!-- &amp; co</title>"
  end

  test "a plain ERB page in the same layout is no envelope" do
    get :plain

    assert_response 200
    assert_includes @response.body, %(<h1 id="plain-page">A plain ERB page</h1>)
    assert_includes @response.body, "<title>Dummy</title>"
    refute_match ENVELOPE, @response.body
    refute_includes @response.body, %(<div id="app">)
    refute_includes @response.body, "turbo-cache-control"
  end

  test "a Turbo request gets the same envelope" do
    @request.headers["X-Turbo-Request-Id"] = "7a1b2c3d"

    get :page

    page = JSON.parse(@response.body[ENVELOPE, 1])

    assert_equal "</script><!-- john", page.dig("data", "author")
  end

  test "a GET's script carries its response path, query included" do
    get :page, params: {tab: "recent"}

    assert_includes @response.body[SCRIPT_TAG], %(data-sg-response-path="/page?tab=recent")
  end

  test "a non-GET's script carries no response path" do
    post :create

    assert_response 422
    assert_match ENVELOPE, @response.body
    refute_includes @response.body[SCRIPT_TAG], "data-sg-response-path"
  end
end
