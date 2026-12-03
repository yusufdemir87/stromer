# frozen_string_literal: true

class REST::WithdrawnPostSerializer < ActiveModel::Serializer
  # Please update app/javascript/mastodon/api_types/notifications.ts when making changes to the attributes
  attributes :url, :withdrawn_at, :reason

  def initialize(object, options = {})
    super(object.is_a?(WithdrawnPost) ? object : WithdrawnPost.new(object), options)
  end

  def withdrawn_at
    object.withdrawn_at.iso8601
  end
end
