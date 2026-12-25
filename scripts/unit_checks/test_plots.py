"""Exercise bundled plotting examples with their save sink intercepted."""
import argparse
import logging
from pathlib import Path
import sys
from unittest.mock import patch

from probe import case


def capture(t, names, kind=None):
    import matplotlib
    import matplotlib.pyplot as plt
    import numpy as np
    from matplotlib.figure import Figure
    from matplotlib.textpath import TextPath
    output = []
    logging.getLogger("matplotlib.font_manager").setLevel(logging.ERROR)

    def inspect(figure, filename, *args, **kwargs):
        dest = Path(filename).resolve()
        t.check(dest.parent == t.tmp / "figures", "Export stays in the figures directory")
        axes = figure.get_axes()
        t.check(bool(axes) and any(a.has_data() for a in axes), "Figure contains plotted data")
        if kind:
            t.check(any(a.name == kind for a in axes), "Projection: " + kind)
        t.check(all(np.isfinite([*a.get_xlim(), *a.get_ylim()]).all() for a in axes), "Finite axes")
        output.append(dest.name)

    def fail(*_args, **_kwargs):
        raise OSError("controlled export failure")

    (t.tmp / "figures").mkdir()
    def local_text(*args, **kwargs):
        # This suite checks series and destinations without the native TeX renderer.
        kwargs["usetex"] = False
        return TextPath(*args, **kwargs)

    for callback in (inspect, fail):
        np.random.seed(22)
        try:
            # Do not start TeX or attempt visual rendering in a data/format test.
            with (matplotlib.rc_context(), patch.object(Figure, "savefig", callback),
                  patch("matplotlib.text.TextPath", local_text),
                  patch.object(Figure, "tight_layout"), patch.object(plt, "show")):
                if callback is inspect:
                    t.cli()
                else:
                    error = t.expect(OSError, t.cli)
                    t.check(str(error) == "controlled export failure", "Do not swallow output failure")
        finally:
            plt.close("all")
    t.check(sorted(output) == sorted(names.split()), "Exact formats and file names")
    t.check(not list((t.tmp / "figures").iterdir()), "No untracked side output")


@case("skills/codex-image-workflow/subskills/figure-optimization/scripts/render_academic_figure.py", "核对科研图的物理尺寸输入和缺失字体错误", "isolated")
def physical_dimensions(t):
    m = t.selected(["parse_args", "validate_font"], argparse=argparse, Path=Path)
    with patch.object(sys, "argv", ["figure", "--csv", "xy.csv", "--simsun", "a", "--times", "b",
                                   "--width-cm", "8.6", "--height-cm", "6", "--dpi", "600"]):
        options = m.parse_args()
    t.check((options.width_cm, options.height_cm, options.dpi) == (8.6, 6, 600), "Physical units")
    t.expect(FileNotFoundError, m.validate_font, options.simsun, "missing")


@case("skills/codex-image-workflow/subskills/imported-codex-home/nature-figure/upstream/assets/figures4papers/figure_CellSpliceNet/plot_ablation.py", "消融图包含绘图数据，导出失败可感知", "sink")
def ablation(t):
    capture(t, "ablation.png")


@case("skills/codex-image-workflow/subskills/imported-codex-home/nature-figure/upstream/assets/figures4papers/figure_CellSpliceNet/plot_comparison.py", "比较图的文件名、坐标轴与写入异常", "sink")
def comparison(t):
    capture(t, "comparison.png")


@case("skills/codex-image-workflow/subskills/imported-codex-home/nature-figure/upstream/assets/figures4papers/figure_Cflows/diffusion_swiss_roll.py", "核对示例散点图输出与保存失败分支", "sink")
def swiss(t):
    capture(t, "diffusion_swiss_roll.png")


@case("skills/codex-image-workflow/subskills/imported-codex-home/nature-figure/upstream/assets/figures4papers/figure_Cflows/plot_comparison_Ablation.py", "消融对照图请求两种输出格式", "sink")
def double_ablation(t):
    capture(t, "figX_comparison_Ablation.png figX_comparison_Ablation.pdf")


@case("skills/codex-image-workflow/subskills/imported-codex-home/nature-figure/upstream/assets/figures4papers/figure_Cflows/plot_comparison_GeneRegulatory.py", "第一组对照图的坐标与双格式导出", "sink")
def paired_plot(t):
    capture(t, "fig2_comparison_GeneRegulatory.png fig2_comparison_GeneRegulatory.pdf")


@case("skills/codex-image-workflow/subskills/imported-codex-home/nature-figure/upstream/assets/figures4papers/figure_Cflows/plot_comparison_Trajectory.py", "轨迹比较图的坐标与双格式导出", "sink")
def trajectories(t):
    capture(t, "fig2_comparison_Trajectory.png fig2_comparison_Trajectory.pdf")


@case("skills/codex-image-workflow/subskills/imported-codex-home/nature-figure/upstream/assets/figures4papers/figure_Dispersion/plot_idea.py", "分布示意图的范围和保存异常", "sink")
def distribution(t):
    capture(t, "idea.png")


@case("skills/codex-image-workflow/subskills/imported-codex-home/nature-figure/upstream/assets/figures4papers/figure_Dispersion/plot_illustration.py", "对照示意图的数据和输出目录", "sink")
def illustration(t):
    capture(t, "illustration.png")


@case("skills/codex-image-workflow/subskills/imported-codex-home/nature-figure/upstream/assets/figures4papers/figure_FPGM/plot_freq_prior.py", "频率图读取合成数组文件，忽略其他文件并拒绝空包")
def frequencies(t):
    import numpy as np
    m = t.load()
    np.savez("case.npz", values=[1, 2, 4])
    t.file("note.txt", "ignored")
    data = m.load_freq_prior_data(t.tmp)
    t.check(list(data) == ["case.npz"] and data["case.npz"]["values"].tolist() == [1, 2, 4], "Data readback")
    t.file("corrupted.npz", b"")
    t.expect((ValueError, EOFError), m.load_freq_prior_data, t.tmp)


@case("skills/codex-image-workflow/subskills/imported-codex-home/nature-figure/upstream/assets/figures4papers/figure_ImmunoStruct/plot_bars.py", "四幅条形图独立命名且保存失败能传回", "sink")
def bars(t):
    capture(t, "bars_comparison_IEDB.png bars_ablation_IEDB.png bars_comparison_Cancer.png bars_ablation_Cancer.png")


@case("skills/codex-image-workflow/subskills/imported-codex-home/nature-figure/upstream/assets/figures4papers/figure_ImmunoStruct/raw_data.py", "内置示例表的标签数量、数值维度与缺行检测")
def table_dimensions(t):
    import numpy as np
    m = t.load()
    tables = [v for k, v in vars(m).items() if k.startswith("data_")]
    t.check(len(tables) == 4, "Expected four example tables")

    def valid(table):
        labels = table.get("methods", table.get("ablations", table.get("coeffs")))
        return (table["mean"].shape == table["std"].shape == (len(labels), len(table["metrics"]))
                and np.isfinite(table["mean"]).all())
    t.check(all(valid(table) for table in tables), "Series match labels")
    t.check(not valid(dict(tables[0], mean=tables[0]["mean"][:-1])), "Missing row detected")


@case("skills/codex-image-workflow/subskills/imported-codex-home/nature-figure/upstream/assets/figures4papers/figure_RNAGenScape/plot_comparison.py", "速度和优化结果分开输出", "sink")
def plot_speed(t):
    capture(t, "results_comparison_speed.png results_comparison_optimization.png")


@case("skills/codex-image-workflow/subskills/imported-codex-home/nature-figure/upstream/assets/figures4papers/figure_RNAGenScape/plot_hole_manifold.py", "带孔曲面保留三维投影", "sink")
def holes(t):
    capture(t, "manifold_holes.png", "3d")


@case("skills/codex-image-workflow/subskills/imported-codex-home/nature-figure/upstream/assets/figures4papers/figure_RNAGenScape/plot_manifold.py", "曲面示例保留三维投影", "sink")
def manifold(t):
    capture(t, "manifold.png", "3d")


@case("skills/codex-image-workflow/subskills/imported-codex-home/nature-figure/upstream/assets/figures4papers/figure_RNAGenScape/plot_sweep.py", "参数扫描图的轴范围与文件名", "sink")
def sweep(t):
    capture(t, "results_sweep.png")


@case("skills/codex-image-workflow/subskills/imported-codex-home/nature-figure/upstream/assets/figures4papers/figure_VIGIL/plot_comparison_radar.py", "雷达图投影与输出路径", "sink")
def radar(t):
    capture(t, "comparison_radar.png", "polar")


@case("skills/codex-image-workflow/subskills/imported-codex-home/nature-figure/upstream/assets/figures4papers/figure_VIGIL/plot_posttraining.py", "训练曲线的坐标和异常返回", "sink")
def curves(t):
    capture(t, "comparison_posttraining.png")


@case("skills/codex-image-workflow/subskills/imported-codex-home/nature-figure/upstream/assets/figures4papers/figure_brainteaser/plot_brute_force.py", "推理示例柱状图的输出约束", "sink")
def brute(t):
    capture(t, "brute_force.png")


@case("skills/codex-image-workflow/subskills/imported-codex-home/nature-figure/upstream/assets/figures4papers/figure_brainteaser/plot_correctness_by_category.py", "分类比较数据与导出异常", "sink")
def category(t):
    capture(t, "correctness_by_category.png")


@case("skills/codex-image-workflow/subskills/imported-codex-home/nature-figure/upstream/assets/figures4papers/figure_brainteaser/plot_correctness_by_subcategory.py", "子分类比较数据与导出异常", "sink")
def subcategory(t):
    capture(t, "correctness_by_subcategory.png")


@case("skills/codex-image-workflow/subskills/imported-codex-home/nature-figure/upstream/assets/figures4papers/figure_brainteaser/plot_rewriting.py", "改写对比图的有效坐标与结果命名", "sink")
def rewriting(t):
    capture(t, "rewriting.png")


@case("skills/codex-image-workflow/subskills/imported-codex-home/nature-figure/upstream/assets/figures4papers/figure_brainteaser/plot_selfcorrection_math.py", "数学自校正示例的导出边界", "sink")
def arithmetic(t):
    capture(t, "selfcorrection_math.png")


@case("skills/codex-image-workflow/subskills/imported-codex-home/nature-figure/upstream/assets/figures4papers/figure_ophthal_review/plot_trend.py", "按月汇总图生成趋势坐标和指定文件名", "sink")
def trend(t):
    capture(t, "trend_by_month.png")
