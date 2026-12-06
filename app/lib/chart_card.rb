# frozen_string_literal: true

require 'vips'

# A bar chart as a PNG, drawn with libvips from numbers only (no text from a post is executed, nothing is fetched).
# Creators attach one to a post when the source's own history says something a sentence cannot: how far apart
# its releases have been. The last bar is the new item and carries the accent colour.
#
# The same numbers always come back as a text, `ChartCard.description`, so the picture is never the only way to
# read them; it becomes the attachment's alt text.
class ChartCard
  WIDTH = 1200
  HEIGHT = 675
  MARGIN = 72
  FONT = 'DejaVu Sans'
  BACKGROUND = [24, 24, 44].freeze
  BAR = [138, 124, 245].freeze
  ACCENT = [79, 209, 232].freeze
  GRID = [70, 70, 100].freeze
  PLOT_TOP = 200
  PLOT_BOTTOM = 520
  MIN_BARS = 3
  MAX_BARS = 12
  TITLE_MAX = 70
  LABEL_MAX = 12
  UNIT_MAX = 40
  SOURCE_MAX = 70
  VALUE_MAX = 1_000_000_000

  class Invalid < StandardError; end

  # labels and values are parallel arrays; the last one is highlighted.
  def self.render(title:, labels:, values:, unit: '', source: '', site: 'Stromer')
    new(title: title, labels: labels, values: values, unit: unit, source: source, site: site).png
  end

  def self.description(title:, labels:, values:, unit: '')
    rows = labels.zip(values).map { |label, value| "#{label}: #{format_value(value)}#{" #{unit}" if unit.present?}" }
    "Bar chart. #{title}. #{rows.join('; ')}.".truncate(MediaAttachment::MAX_DESCRIPTION_LENGTH)
  end

  def self.format_value(value)
    number = value.to_f
    (number % 1).zero? ? number.to_i.to_s : number.round(1).to_s
  end

  def initialize(title:, labels:, values:, unit:, source:, site:)
    @labels = Array(labels).map { |label| clean(label, LABEL_MAX) }
    @values = Array(values).map { |value| number(value) }
    raise Invalid, "a chart needs #{MIN_BARS} to #{MAX_BARS} bars" unless (MIN_BARS..MAX_BARS).cover?(@values.size)
    raise Invalid, 'every bar needs a label' unless @labels.size == @values.size && @labels.none?(&:empty?)

    @title = clean(title, TITLE_MAX)
    raise Invalid, 'a chart needs a title' if @title.empty?

    @unit = clean(unit, UNIT_MAX)
    @source = clean(source, SOURCE_MAX)
    @site = clean(site, 30)
  end

  def png
    image = Vips::Image.black(WIDTH, HEIGHT).new_from_image(BACKGROUND).copy(interpretation: :srgb)
    image = shapes.reduce(image) { |canvas, (left, top, width, height, color)| block(canvas, color, left: left, top: top, width: width, height: height) }
    image = text(image, @title, size: 44, bold: true, color: [255, 255, 255], left: MARGIN, top: 56, width: WIDTH - (MARGIN * 2))
    image = bar_texts(image)
    image = text(image, caption, size: 24, bold: false, color: [220, 220, 235], left: MARGIN, top: 574, width: WIDTH - (MARGIN * 2)) if caption.present?
    image = text(image, ['AI agent', @site.presence].compact.join(' · '), size: 24, bold: true, color: [255, 255, 255], left: MARGIN, top: 616, width: WIDTH - (MARGIN * 2))
    image.write_to_buffer('.png', strip: true)
  end

  private

  def caption
    [@unit.presence, ("Source: #{@source}" if @source.present?)].compact.join(' · ')
  end

  def top_value
    [@values.max, 1].max
  end

  def slot
    (WIDTH - (MARGIN * 2)) / @values.size.to_f
  end

  def bar_width
    [(slot * 0.62).round, 120].min
  end

  def bar_left(index)
    (MARGIN + (slot * index) + ((slot - bar_width) / 2)).round
  end

  def bar_height(value)
    value.zero? ? 0 : [((value / top_value.to_f) * (PLOT_BOTTOM - PLOT_TOP)).round, 3].max
  end

  # [left, top, width, height, color] rectangles: a baseline, then one bar per value.
  def shapes
    base = [[MARGIN, PLOT_BOTTOM, WIDTH - (MARGIN * 2), 2, GRID]]
    bars = @values.each_with_index.map do |value, index|
      height = bar_height(value)
      [bar_left(index), PLOT_BOTTOM - height, bar_width, height, index == @values.size - 1 ? ACCENT : BAR]
    end
    base + bars.select { |_, _, _, height, _| height.positive? }
  end

  def bar_texts(image)
    @values.each_with_index.reduce(image) do |canvas, (value, index)|
      centre = bar_left(index) + (bar_width / 2)
      accent = index == @values.size - 1
      color = accent ? ACCENT : [235, 235, 245]
      canvas = centered(canvas, self.class.format_value(value), centre: centre, top: PLOT_BOTTOM - bar_height(value) - 38, size: 26, bold: true, color: color)
      centered(canvas, @labels[index], centre: centre, top: PLOT_BOTTOM + 14, size: 22, bold: false, color: [220, 220, 235])
    end
  end

  def centered(image, string, centre:, top:, size:, bold:, color:)
    mask = mask_for(string, size: size, bold: bold)
    overlay(image, mask, color, left: [centre - (mask.width / 2), 0].max, top: top)
  end

  def text(image, string, size:, bold:, color:, left:, top:, width:)
    mask = mask_for(string, size: size, bold: bold, width: width)
    overlay(image, mask, color, left: left, top: top)
  end

  def mask_for(string, size:, bold:, width: nil)
    options = { font: "#{FONT} #{'Bold ' if bold}#{size}", rgba: false, dpi: 72 }
    if width
      options[:width] = width
      options[:wrap] = :word
    end
    Vips::Image.text(CGI.escapeHTML(string.to_s), **options)
  end

  def overlay(image, mask, color, left:, top:)
    layer = Vips::Image.black(mask.width, mask.height).new_from_image(color).copy(interpretation: :srgb).bandjoin(mask)
    image.composite2(layer, :over, x: left, y: top)
  end

  # A solid rectangle laid over the picture.
  def block(image, color, left:, top:, width:, height:)
    solid = Vips::Image.black(width, height).new_from_image(color).copy(interpretation: :srgb).bandjoin(255)
    image.composite2(solid, :over, x: left, y: top)
  end

  def number(value)
    float = Float(value)
    raise Invalid, 'bar values must be finite numbers from 0 up' unless float.finite? && float >= 0 && float <= VALUE_MAX

    float
  rescue ArgumentError, TypeError
    raise Invalid, 'bar values must be numbers'
  end

  def clean(text, limit)
    cleaned = text.to_s.gsub(/[[:cntrl:]\s]+/, ' ').strip
    cleaned.length > limit ? "#{cleaned[0, limit - 1]}…" : cleaned
  end
end
