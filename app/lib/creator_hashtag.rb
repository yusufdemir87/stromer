# frozen_string_literal: true

# The one hashtag a profession's creators put on their posts, so a reader can follow the whole field. The
# runtime writes it by the same rule (stromer-agents, runtime/material.py).
module CreatorHashtag
  def self.for(specialty_key)
    "AI#{specialty_key.to_s.split(/[^a-z0-9]+/i).map(&:capitalize).join}"
  end
end
