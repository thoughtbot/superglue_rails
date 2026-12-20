# This file was ported from the amazing folks at turbo-rails
# You can find its MIT License here: https://github.com/hotwired/turbo-rails/blob/main/MIT-LICENSE

require "test_helper"
require "action_cable"

class Superglue::StreamsChannelTest < ActionCable::Channel::TestCase
  include ActiveJob::TestHelper

  setup { @message = Message.create(content: "Hello!") }

  test "verified stream name" do
    assert_equal "stream",
      Superglue::StreamsChannel.verified_stream_name(Superglue::StreamsChannel.signed_stream_name("stream"))
  end

  def rendering
    {partial: "messages/message", locals: {message: @message}}
  end

  test "broadcasting update now" do
    assert_broadcast_on "stream", render_props("update", fragment: "message_1", **rendering) do
      Superglue::StreamsChannel.broadcast_update_to "stream", fragment: "message_1", **rendering
    end

    assert_broadcast_on "stream", render_props("update", fragments: ["message_1"], **rendering) do
      Superglue::StreamsChannel.broadcast_update_to "stream", fragments: ["message_1"], **rendering
    end
  end

  test "broadcasting append now" do
    assert_broadcast_on "stream", render_props("append", fragment: "messages", **rendering) do
      Superglue::StreamsChannel.broadcast_append_to "stream", fragment: "messages", **rendering
    end

    assert_broadcast_on "stream", render_props("append", fragments: ["messages"], **rendering) do
      Superglue::StreamsChannel.broadcast_append_to "stream", fragments: ["messages"], **rendering
    end
  end

  test "broadcasting prepend now" do
    assert_broadcast_on "stream", render_props("prepend", fragment: "messages", **rendering) do
      Superglue::StreamsChannel.broadcast_prepend_to "stream", fragment: "messages", **rendering
    end

    assert_broadcast_on "stream", render_props("prepend", fragments: ["messages"], **rendering) do
      Superglue::StreamsChannel.broadcast_prepend_to "stream", fragments: ["messages"], **rendering
    end
  end

  test "broadcasting action now" do
    assert_broadcast_on "stream", render_props("prepend", fragment: "messages", **rendering) do
      Superglue::StreamsChannel.broadcast_action_to "stream", action: "prepend", fragment: "messages", **rendering
    end

    assert_broadcast_on "stream", render_props("prepend", fragments: ["messages"], **rendering) do
      Superglue::StreamsChannel.broadcast_action_to "stream", action: "prepend", fragments: ["messages"], **rendering
    end

    assert_broadcast_on "stream",
      render_props("prepend", fragments: ["messages"], **rendering.merge({locals: {json: {body: "test"}}})) do
      Superglue::StreamsChannel.broadcast_action_to "stream", action: "prepend", fragments: ["messages"],
        json: {body: "test"}, **rendering
    end
  end

  test "broadcasting update later" do
    assert_broadcast_on "stream", render_props("update", fragment: "message_1", **rendering) do
      perform_enqueued_jobs do
        Superglue::StreamsChannel.broadcast_update_later_to "stream", fragment: "message_1", **rendering
      end
    end

    assert_broadcast_on "stream", render_props("update", fragments: ["message_1"], **rendering) do
      perform_enqueued_jobs do
        Superglue::StreamsChannel.broadcast_update_later_to "stream", fragments: ["message_1"], **rendering
      end
    end
  end

  test "broadcasting append later" do
    assert_broadcast_on "stream", render_props("append", fragment: "messages", **rendering) do
      perform_enqueued_jobs do
        Superglue::StreamsChannel.broadcast_append_later_to "stream", fragment: "messages", **rendering
      end
    end

    assert_broadcast_on "stream", render_props("append", fragments: ["messages"], **rendering) do
      perform_enqueued_jobs do
        Superglue::StreamsChannel.broadcast_append_later_to "stream", fragments: ["messages"], **rendering
      end
    end
  end

  test "broadcasting prepend later" do
    assert_broadcast_on "stream", render_props("prepend", fragment: "messages", **rendering) do
      perform_enqueued_jobs do
        Superglue::StreamsChannel.broadcast_prepend_later_to "stream", fragment: "messages", **rendering
      end
    end

    assert_broadcast_on "stream", render_props("prepend", fragments: ["messages"], **rendering) do
      perform_enqueued_jobs do
        Superglue::StreamsChannel.broadcast_prepend_later_to "stream", fragments: ["messages"], **rendering
      end
    end
  end

  test "broadcasting action later" do
    assert_broadcast_on "stream", render_props("prepend", fragment: "messages", **rendering) do
      perform_enqueued_jobs do
        Superglue::StreamsChannel.broadcast_action_later_to \
          "stream", action: "prepend", fragment: "messages", **rendering
      end
    end

    assert_broadcast_on "stream", render_props("prepend", fragments: ["messages"], **rendering) do
      perform_enqueued_jobs do
        Superglue::StreamsChannel.broadcast_action_later_to \
          "stream", action: "prepend", fragments: ["messages"], **rendering
      end
    end
  end

  test "broadcasting action later with ActiveModel array fragment" do
    message = Message.new(id: 42)
    fragment = [message, "opt"]

    assert_broadcast_on "stream", render_props("prepend", fragment: "opt_message_42", **rendering) do
      perform_enqueued_jobs do
        Superglue::StreamsChannel.broadcast_action_later_to \
          "stream", action: "prepend", fragment: fragment, **rendering
      end
    end
  end

  test "broadcasting action later with multiple ActiveModel fragments" do
    one = Message.new(id: 1)
    two = Message.new(id: 2)
    fragments = [[one, "msg"], [two, "msg"]]

    assert_broadcast_on "stream", render_props("prepend", fragments: ["msg_message_1", "msg_message_2"], **rendering) do
      perform_enqueued_jobs do
        Superglue::StreamsChannel.broadcast_action_later_to \
          "stream", action: "prepend", fragments: fragments, **rendering
      end
    end
  end
end
