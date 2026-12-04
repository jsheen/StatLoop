"""The optional interference audit: stage order, inputs, resume, and the graph. No LLM."""

from statloop.interference import graph, pipeline


def test_stages_in_order_with_web_budgets():
    keys = [s.key for s in pipeline.STAGES]
    assert keys == ["01_interference", "02_research", "03_cards", "04_critique", "05_plans"]
    assert [s.web_searches for s in pipeline.STAGES] == [6, 15, 0, 8, 0]


def test_user_ideas_reach_only_critique_plans_and_summary():
    by_key = {s.key: s for s in [*pipeline.STAGES, pipeline.SUMMARY_STAGE]}
    for key, stage in by_key.items():
        text = pipeline.build_input(stage, "desc", {}, ideas="my idea")
        assert ("<user_ideas>" in text) == (key in pipeline.IDEA_STAGES)


def test_input_carries_earlier_stages_and_states_the_budget():
    research = pipeline.STAGES[1]
    text = pipeline.build_input(research, "desc", {"01_interference": "channel map"})
    assert "channel map" in text and "at most 15 web searches" in text
    assert "Budget" not in pipeline.build_input(pipeline.STAGES[2], "desc", {})


def test_resume_reuses_the_recorded_input(tmp_path):
    given = tmp_path / "given.md"
    given.write_text("first")
    recorded = tmp_path / "00_input.md"
    assert pipeline.recorded_or_new(recorded, given) == "first"
    given.write_text("changed")
    assert pipeline.recorded_or_new(recorded, given) == "first"
    assert pipeline.recorded_or_new(tmp_path / "00_ideas.md", None) is None


def test_finished_stage_is_not_rerun(tmp_path):
    (tmp_path / "01_interference.md").write_text("saved")
    out = pipeline.run_stage(pipeline.STAGES[0], "api", None, tmp_path, "desc", {}, None)
    assert out == "saved"


def test_graph_runs_stages_then_report(tmp_path):
    for stage in [*pipeline.STAGES, pipeline.SUMMARY_STAGE]:
        (tmp_path / f"{stage.key}.md").write_text(f"{stage.key} text")
    final = graph.build_graph("api", None, tmp_path).invoke({"description": "d", "ideas": None, "outputs": {}})
    assert list(final["outputs"]) == [s.key for s in pipeline.STAGES]
    report = (tmp_path / "report.md").read_text()
    assert "06_summary text" in report and "[Agent 5: Full plans for the selected ideas](05_plans.md)" in report
