require "test_helper"

class DS::ProgressBarTest < ViewComponent::TestCase
  test "fills to the clamped percent in the tone's colour" do
    render_inline(DS::ProgressBar.new(percent: 140, tone: :success))
    assert_selector ".bg-success[style*='width: 100.0%']"

    render_inline(DS::ProgressBar.new(percent: -5))
    assert_selector ".bg-subdued[style*='width: 0.0%']"
  end

  test "is a progressbar only when labelled" do
    render_inline(DS::ProgressBar.new(percent: 30, label: "Paid"))
    assert_selector "[role='progressbar'][aria-valuenow='30.0'][aria-label='Paid']"

    render_inline(DS::ProgressBar.new(percent: 30))
    assert_no_selector "[role='progressbar']"
  end

  test "draws a marker at a threshold" do
    render_inline(DS::ProgressBar.new(percent: 80, marker_percent: 50, marker_label: "Nisab"))
    assert_selector "[title='Nisab'][style*='left: 50.0%']"

    render_inline(DS::ProgressBar.new(percent: 80))
    assert_no_selector "[title]"
  end
end
