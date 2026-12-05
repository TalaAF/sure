class SegmentRingComponentPreview < ViewComponent::Preview
  # @param completed number
  # @param current_percent number
  # @param tone select ["success", "warning", "destructive", "neutral"]
  def default(completed: 8, current_percent: 40, tone: "success")
    segments = Array.new(12) do |index|
      state = if index < completed then :complete
      elsif index == completed then :current
      else :upcoming
      end
      { state: state, title: "Month #{index + 1}" }
    end

    render DS::SegmentRing.new(segments: segments, current_percent: current_percent, tone: tone.to_sym,
                               label: "#{completed} of 12 months complete",
                               legend: { complete: "Completed", current: "Current", upcoming: "Remaining" }) do
      "#{completed} / 12"
    end
  end
end
