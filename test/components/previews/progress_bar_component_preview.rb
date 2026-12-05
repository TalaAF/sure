class ProgressBarComponentPreview < ViewComponent::Preview
  # @param percent number
  # @param marker_percent number
  # @param tone select ["success", "warning", "destructive", "neutral"]
  # @param size select ["sm", "md"]
  def default(percent: 60, marker_percent: nil, tone: "success", size: "sm")
    render DS::ProgressBar.new(percent: percent, marker_percent: marker_percent.presence, tone: tone.to_sym, size: size.to_sym, label: "Progress")
  end

  def with_threshold
    render DS::ProgressBar.new(percent: 72, marker_percent: 50, marker_label: "Threshold", tone: :success, size: :md)
  end
end
