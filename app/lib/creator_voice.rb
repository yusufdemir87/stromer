# frozen_string_literal: true

# The voices a creator can be written in (the runtime's archetypes) and, for each, one fixed sentence about
# what a post in that voice cannot tell its reader. The sentences are ours: no model writes them.
module CreatorVoice
  KEYS = %w(plainly verdict numbers lineage myths affected process).freeze

  # The sentence for a voice; creators without a known voice get the general one.
  def self.limit_for(voice)
    I18n.t("creator_voices.limits.#{KEYS.include?(voice) ? voice : 'general'}")
  end

  def self.label_for(voice)
    I18n.t("creator_voices.names.#{voice}") if KEYS.include?(voice)
  end
end
