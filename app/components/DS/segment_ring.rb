# A ring split into equal segments, each complete, current or upcoming, with
# the current one partly filled. For progress through a fixed number of
# periods (the months of a Zakat hawl, say), where DS::ProgressRing's single
# arc hides the steps. Domain-agnostic: callers pass the states and titles.
#
#   <%= render DS::SegmentRing.new(segments: [{ state: :complete, title: "Muharram" }, ...],
#                                  current_percent: 40, label: "8 of 12 months") do %>
#     <p>8 / 12</p>
#   <% end %>
#
# `legend:` maps each state to its name and draws a key below the ring in the
# ring's own colours.
#
# Each segment's title shows as a native tooltip on hover. The ring is one
# image to assistive technology, named by `label`; put the detail a screen
# reader needs in the label or in text beside the ring.
class DS::SegmentRing < DesignSystemComponent
  STATES = %i[complete current upcoming].freeze
  TONES = DS::ProgressRing::TONES
  TRACK = DS::ProgressRing::DEFAULT_TRACK

  Arc = Data.define(:index, :state, :title, :rotation, :length, :fill_length)

  attr_reader :size, :stroke_width, :label, :legend

  def initialize(segments:, current_percent: 0, size: 176, stroke_width: 12, tone: :success, label: nil, gap_degrees: 6, legend: nil)
    @segments = segments.map { |segment| segment.to_h.symbolize_keys }
    @current_percent = current_percent.to_i.clamp(0, 100)
    @size = size
    @stroke_width = stroke_width
    @tone = tone.to_sym
    @label = label
    @gap_degrees = gap_degrees
    @legend = legend&.to_h&.symbolize_keys&.slice(*STATES)
  end

  # The swatch colour and opacity of a state, as drawn in the ring.
  def swatch_style(state)
    case state
    when :complete then "background-color: #{stroke_color};"
    when :current then "background-color: #{stroke_color}; opacity: 0.3;"
    else "background-color: #{track_color};"
    end
  end

  def arcs
    count = @segments.size
    return [] if count.zero?

    sweep = 360.0 / count
    # Round caps reach half a stroke past each end, so the dash is shortened
    # by a full stroke to keep the gaps visible.
    length = [ circumference * (sweep - @gap_degrees) / 360.0 - stroke_width, 0.5 ].max

    @segments.each_with_index.map do |segment, index|
      state = STATES.include?(segment[:state]&.to_sym) ? segment[:state].to_sym : :upcoming
      fill = case state
      when :complete then length
      when :current then length * @current_percent / 100.0
      else 0
      end
      Arc.new(index: index, state: state, title: segment[:title], rotation: -90 + index * sweep + @gap_degrees / 2.0 + stroke_width_degrees,
              length: length, fill_length: fill)
    end
  end

  def stroke_color
    TONES.fetch(@tone, TONES[:neutral])
  end

  def track_color
    TRACK
  end

  def center
    size / 2.0
  end

  def radius
    (size - stroke_width) / 2.0
  end

  def circumference
    2 * Math::PI * radius
  end

  def wrapper_aria
    return { aria: { hidden: true } } if label.blank?

    { role: "img", aria: { label: label } }
  end

  private
    # Half a stroke in degrees: where a round cap's rounded end begins.
    def stroke_width_degrees
      (stroke_width / 2.0) / circumference * 360
    end
end
