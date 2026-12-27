require "active_support/concern"

module Superglue
  module Rendering
    extend ActiveSupport::Concern

    included do |base|
      base.class_attribute :_ssr_context_block, instance_accessor: true, default: nil
    end

    class_methods do
      def ssr_context(&block)
        self._ssr_context_block = block
      end
    end

    def default_render
      if request.format.json? && !template_exists?(action_name, _prefixes, false)
        render inline: "", layout: true
      else
        super
      end
    end

    def _render_template(options = {})
      @_render_options ||= options
      super
    end

    # The page JSON as an inert script in the body, so the HTML response is
    # also a Turbo envelope: the Turbo navigator renders the page from it.
    # json_escape keeps `</script>` and `<!--` out of it; its escapes are
    # still valid JSON.
    #
    # A GET's page belongs to the URL it was requested at: after a redirect,
    # the final one, which Turbo only shows once it has rendered. The script
    # carries it in data-sg-response-path. A non-GET renders in place or
    # redirects, so its page is the one Turbo shows, and the script carries
    # none. Behind a proxy that rewrites paths, request.fullpath must still
    # match the browser's URL.
    def superglue_page_script
      if superglue_page?
        escaped_json = ERB::Util.json_escape(superglue_page_json).html_safe
        response_path = request.fullpath if request.get?

        helpers.tag.script(
          escaped_json,
          type: "application/json",
          id: "__SUPERGLUE_PAGE__",
          data: {sg_response_path: response_path}
        )
      end
    end

    # The page JSON's `title`, for <title>. The props template renders in its
    # own view context, so its content_for(:title) never reaches the layout.
    def superglue_page_title
      if superglue_page? && superglue_page_json.present?
        JSON.parse(superglue_page_json)["title"]
      end
    end

    # A Superglue page has a props template. Anything else, e.g. a plain ERB
    # page, renders as plain HTML in the same layout, with no envelope.
    def superglue_page?
      options = @_render_options

      if options.nil?
        false
      elsif @_superglue_page.nil?
        @_superglue_page = template_exists?(options[:template], options[:prefixes], formats: [:json])
      else
        @_superglue_page
      end
    end

    def render_props
      if @_render_options
        options = @_render_options

        if template_exists?(options[:template], options[:prefixes], formats: [:json])
          _render_template(options.merge({formats: [:json], layout: _layout_for_option(true)})).strip.html_safe
        else
          options.delete(:template)
          options.delete(:action)
          _render_template(options.merge({inline: "", formats: [:json], layout: _layout_for_option(true)})).strip.html_safe
        end
      else
        ""
      end
    end

    private

    def superglue_page_json
      @_superglue_page_json ||= render_props
    end
  end
end
