require "test_helper"

class DS::SegmentRingTest < ViewComponent::TestCase
  def segments(complete:, total: 12)
    Array.new(total) do |index|
      state = if index < complete then :complete
      elsif index == complete then :current
      else :upcoming
      end
      { state: state, title: "Month #{index + 1}" }
    end
  end

  test "draws one group per segment, titled, plus the current month's fill" do
    render_inline(DS::SegmentRing.new(segments: segments(complete: 8), current_percent: 50, label: "8 of 12"))

    assert_selector "g[data-segment-state]", count: 12
    assert_selector "g[data-segment-state='complete']", count: 8
    assert_selector "g[data-segment-state='current'] circle", count: 2
    assert_selector "g[data-segment-state='upcoming']", count: 3
    assert_selector "title", text: "Month 1"
  end

  test "is an image named by its label, or decorative without one" do
    render_inline(DS::SegmentRing.new(segments: segments(complete: 2), label: "2 of 12 months"))
    assert_selector "[role='img'][aria-label='2 of 12 months']"

    render_inline(DS::SegmentRing.new(segments: segments(complete: 2)))
    assert_no_selector "[role='img']"
  end

  test "renders center content and a legend in the ring's colours" do
    render_inline(DS::SegmentRing.new(segments: segments(complete: 1), tone: :warning,
                                      legend: { complete: "Done", current: "Now", upcoming: "Later" })) { "1 / 12" }

    assert_text "1 / 12"
    assert_selector "li", text: "Done"
    assert_selector "li span[style*='var(--color-warning)']", count: 2
  end

  test "an unknown state is drawn as upcoming and segments keep a gap" do
    ring = DS::SegmentRing.new(segments: [ { state: :bogus } ] * 12)

    assert ring.arcs.all? { |arc| arc.state == :upcoming }
    assert ring.arcs.first.length < ring.circumference / 12
  end
end
