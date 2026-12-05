# A thin linear progress bar: "X% of one thing" in a row or card, where a
# DS::ProgressRing would be too tall. An optional marker draws a threshold on
# the track (a target, a minimum), so a value can be read against it.
#
#   <%= render DS::ProgressBar.new(percent: 60, tone: :success, label: "Paid") %>
#   <%= render DS::ProgressBar.new(percent: 80, marker_percent: 50, marker_label: "Threshold") %>
#
# With a label it is a progressbar to assistive technology; without one it is
# decorative and the caller states the value in text.
class DS::ProgressBar < DesignSystemComponent
  TONES = {
    success: "bg-success",
    warning: "bg-warning",
    destructive: "bg-destructive",
    neutral: "bg-subdued"
  }.freeze
  SIZES = { sm: "h-1.5", md: "h-2.5" }.freeze

  attr_reader :label, :marker_label

  def initialize(percent:, tone: :neutral, size: :sm, label: nil, marker_percent: nil, marker_label: nil)
    @percent = percent
    @tone = tone.to_sym
    @size = size.to_sym
    @label = label
    @marker_percent = marker_percent
    @marker_label = marker_label
  end

  def clamped_percent
    clamp(@percent)
  end

  def marker_percent
    clamp(@marker_percent) unless @marker_percent.nil?
  end

  def fill_class
    TONES.fetch(@tone, TONES[:neutral])
  end

  def height_class
    SIZES.fetch(@size, SIZES[:sm])
  end

  def wrapper_aria
    return { aria: { hidden: true } } if label.blank?

    { role: "progressbar", aria: { valuenow: clamped_percent, valuemin: 0, valuemax: 100, label: label } }
  end

  private
    def clamp(value)
      value.to_f.clamp(0.0, 100.0).round(1)
    end
end
