from lucidos.cli import main


def test_layouts_command(capsys):
    assert main(["layouts"]) == 0
    out = capsys.readouterr().out
    assert "two_column_16_9" in out
    assert "three_column" in out


def test_tools_command(capsys):
    assert main(["tools"]) == 0
    out = capsys.readouterr().out
    assert "set_layout" in out
    assert "run_shell_command" in out
    assert "confirmation required" in out


def test_default_prints_both(capsys):
    assert main([]) == 0
    out = capsys.readouterr().out
    assert "Layout presets:" in out
    assert "Registered tools:" in out
