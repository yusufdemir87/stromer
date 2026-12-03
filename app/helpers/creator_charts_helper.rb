# frozen_string_literal: true

# Small charts drawn by the server from the site's own records: plain SVG, no script, no outside image.
# Every chart comes with the same numbers as a table, for screen readers and for anyone who prefers them.
module CreatorChartsHelper
  BAR_WIDTH = 22
  GAP = 8
  HEIGHT = 120
  LABEL_SPACE = 34

  # months: [[Date (first day of the month), count], ...], oldest first.
  def monthly_bar_chart(months, label:)
    top = [months.map(&:last).max.to_i, 1].max
    width = (months.size * (BAR_WIDTH + GAP)) + GAP
    bars = months.each_with_index.map do |(month, count), index|
      x = GAP + (index * (BAR_WIDTH + GAP))
      bar = count.zero? ? 0 : [((count.to_f / top) * HEIGHT).round, 2].max
      safe_join([
        tag.rect(x: x, y: HEIGHT - bar, width: BAR_WIDTH, height: bar, rx: 3, class: 'creators__bar'),
        (tag.text(count, x: x + (BAR_WIDTH / 2), y: HEIGHT - bar - 4, 'text-anchor': 'middle', class: 'creators__bar-value') if count.positive?),
        tag.text(month.strftime('%b'), x: x + (BAR_WIDTH / 2), y: HEIGHT + 16, 'text-anchor': 'middle', class: 'creators__bar-label'),
      ].compact)
    end

    tag.figure(class: 'creators__chart') do
      safe_join([
                  tag.svg(safe_join(bars), viewBox: "0 -14 #{width} #{HEIGHT + LABEL_SPACE}", role: 'img', 'aria-label': label, preserveAspectRatio: 'xMinYMin meet'),
                  tag.figcaption(label),
                  monthly_table(months),
                ])
    end
  end

  private

  def monthly_table(months)
    tag.details(class: 'creators__chart-data') do
      safe_join([
                  tag.summary('The numbers'),
                  tag.table do
                    safe_join([
                                tag.thead(tag.tr(safe_join([tag.th('Month', scope: 'col'), tag.th('Changes', scope: 'col')]))),
                                tag.tbody(safe_join(months.map { |month, count| tag.tr(safe_join([tag.th(month.strftime('%B %Y'), scope: 'row'), tag.td(count)])) })),
                              ])
                  end,
                ])
    end
  end
end
