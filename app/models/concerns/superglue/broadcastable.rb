# This file was ported from the amazing folks at turbo-rails
# You can find its MIT License here: https://github.com/hotwired/turbo-rails/blob/main/MIT-LICENSE

module Superglue::Broadcastable
  extend ActiveSupport::Concern

  included do
    thread_mattr_accessor :suppressed_superglue_broadcasts, instance_accessor: false
    delegate :suppressed_superglue_broadcasts?, to: "self.class"
  end

  module ClassMethods
    def broadcasts_props_to(stream, inserts_by: :append, target: broadcast_props_target_default, save_target: nil, **rendering)
      after_create_commit -> { broadcast_action_props_later_to(stream.try(:call, self) || send(stream), action: inserts_by, target: target.try(:call, self) || target, save_target: save_target&.try(:call, self), **rendering) }
      after_update_commit -> { broadcast_update_props_later_to(stream.try(:call, self) || send(stream), **rendering) }
    end

    def broadcasts_props(stream = model_name.plural, inserts_by: :append, target: broadcast_props_target_default, save_target: nil, **rendering)
      after_create_commit -> { broadcast_action_props_later_to(stream, action: inserts_by, target: target.try(:call, self) || target, save_target: save_target&.try(:call, self), **rendering) }
      after_update_commit -> { broadcast_update_props_later(**rendering) }
    end

    def broadcast_props_target_default
      model_name.plural
    end

    def suppressing_superglue_broadcasts(&block)
      original, self.suppressed_superglue_broadcasts = suppressed_superglue_broadcasts, true
      yield
    ensure
      self.suppressed_superglue_broadcasts = original
    end

    def suppressed_superglue_broadcasts?
      suppressed_superglue_broadcasts
    end
  end

  # add target?
  def broadcast_update_props_to(*streamables, **rendering)
    Superglue::StreamsChannel.broadcast_update_to(*streamables, **extract_props_options_and_add_target(rendering, target: self)) unless suppressed_superglue_broadcasts?
  end

  def broadcast_update_props(**rendering)
    broadcast_update_props_to self, **rendering
  end

  # todo save_target: true
  def broadcast_append_props_to(*streamables, target: broadcast_props_target_default, save_target: nil, **rendering)
    Superglue::StreamsChannel.broadcast_append_to(*streamables, save_target: save_target, **extract_props_options_and_add_target(rendering, target: target)) unless suppressed_superglue_broadcasts?
  end

  def broadcast_append_props(target: broadcast_props_target_default, save_target: nil, **rendering)
    broadcast_append_props_to self, target: target, save_target: save_target, **rendering
  end

  def broadcast_prepend_props_to(*streamables, target: broadcast_props_target_default, save_target: nil, **rendering)
    Superglue::StreamsChannel.broadcast_prepend_to(*streamables, save_target: save_target, **extract_props_options_and_add_target(rendering, target: target)) unless suppressed_superglue_broadcasts?
  end

  def broadcast_prepend_props(target: broadcast_props_target_default, save_target: nil, **rendering)
    broadcast_prepend_props_to self, target: target, save_target: save_target, **rendering
  end

  # todo rename options to js_options
  def broadcast_action_props_to(*streamables, action:, target: broadcast_props_target_default, options: {}, **rendering)
    Superglue::StreamsChannel.broadcast_action_to(*streamables, action: action, options: options, **extract_props_options_and_add_target(rendering, target: target)) unless suppressed_superglue_broadcasts?
  end

  def broadcast_action_props(action, target: broadcast_props_target_default, options: {}, **rest)
    broadcast_action_props_to self, action: action, target: target, options: options, **rest
  end

  def broadcast_update_props_later_to(*streamables, **rendering)
    Superglue::StreamsChannel.broadcast_update_later_to(*streamables, **extract_props_options_and_add_target(rendering, target: self)) unless suppressed_superglue_broadcasts?
  end

  def broadcast_update_props_later(**rendering)
    broadcast_update_props_later_to self, **rendering
  end

  def broadcast_append_props_later_to(*streamables, target: broadcast_props_target_default, save_target: nil, **rendering)
    Superglue::StreamsChannel.broadcast_append_later_to(*streamables, save_target: save_target, **extract_props_options_and_add_target(rendering, target: target)) unless suppressed_superglue_broadcasts?
  end

  def broadcast_append_props_later(target: broadcast_props_target_default, save_target: nil, **rendering)
    broadcast_append_props_later_to self, target: target, save_target: save_target, **rendering
  end

  def broadcast_prepend_props_later_to(*streamables, target: broadcast_props_target_default, save_target: nil, **rendering)
    Superglue::StreamsChannel.broadcast_prepend_later_to(*streamables, save_target: save_target, **extract_props_options_and_add_target(rendering, target: target)) unless suppressed_superglue_broadcasts?
  end

  def broadcast_prepend_props_later(target: broadcast_props_target_default, save_target: nil, **rendering)
    broadcast_prepend_props_later_to self, target: target, save_target: save_target, **rendering
  end

  def broadcast_action_props_later_to(*streamables, action:, target: broadcast_props_target_default, options: {}, **rendering)
    Superglue::StreamsChannel.broadcast_action_later_to(*streamables, action: action, options: options, **extract_props_options_and_add_target(rendering, target: target)) unless suppressed_superglue_broadcasts?
  end

  def broadcast_action_props_later(action:, target: broadcast_props_target_default, options: {}, **rendering)
    broadcast_action_props_later_to self, action: action, target: target, options: options, **rendering
  end

  def broadcast_props_target_default
    self.class.broadcast_props_target_default
  end

  private

  def extract_props_options_and_add_target(rendering = {}, target: broadcast_props_target_default)
    broadcast_props_rendering_with_defaults(rendering).tap do |options|
      options[:target] = target if !options.key?(:target) && !options.key?(:targets)
    end
  end

  def broadcast_props_rendering_with_defaults(options)
    options.tap do |o|
      # Add the current instance into the locals with the element name (which is the un-namespaced name)
      # as the key. This parallels how the ActionView::ObjectRenderer would create a local variable.
      o[:locals] = (o[:locals] || {}).reverse_merge(model_name.element.to_sym => self).compact

      # if none of these options are passed in, it will set a partial from #to_partial_path
      o[:partial] ||= to_partial_path
    end
  end
end
