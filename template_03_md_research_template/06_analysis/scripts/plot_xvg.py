from pathlib import Path

import matplotlib as mpl
import matplotlib.pyplot as plt
import numpy as np


ROOT = Path(__file__).resolve().parents[1]
XVG_DIR = ROOT / "xvg"
FIG_DIR = ROOT / "figures"
FIG_DIR.mkdir(parents=True, exist_ok=True)

mpl.rcParams.update(
    {
        "font.family": "sans-serif",
        "font.size": 11,
        "axes.linewidth": 1.2,
        "xtick.major.width": 1.2,
        "ytick.major.width": 1.2,
        "xtick.direction": "in",
        "ytick.direction": "in",
        "axes.spines.top": False,
        "axes.spines.right": False,
        "figure.dpi": 150,
    }
)


def load_xvg(path, ps_to_ns=True):
    data = np.loadtxt(path, comments=("#", "@"))
    x = data[:, 0] / 1000 if ps_to_ns else data[:, 0]
    return x, data[:, 1]


def smooth(y, window=30):
    if len(y) < window:
        return y
    pad = window // 2
    y_pad = np.pad(y, pad, mode="edge")
    return np.convolve(y_pad, np.ones(window) / window, mode="valid")[: len(y)]


def plot_timeseries(filename, ylabel, output, ref=None, ylim=None):
    path = XVG_DIR / filename
    if not path.exists():
        print(f"skip: {path} not found")
        return

    t, y = load_xvg(path)
    fig, ax = plt.subplots(figsize=(5, 3.5))
    ax.plot(t, y, color="#A8A8A8", lw=0.5, alpha=0.75)
    ax.plot(t, smooth(y), color="#2166AC", lw=1.6)
    if ref is not None:
        ax.axhline(ref, color="#D73027", lw=1.0, ls="--", alpha=0.8)
    ax.set_xlabel("Time (ns)")
    ax.set_ylabel(ylabel)
    if ylim is not None:
        ax.set_ylim(*ylim)
    fig.savefig(FIG_DIR / f"{output}.png", dpi=300, bbox_inches="tight")
    fig.savefig(FIG_DIR / f"{output}.svg", bbox_inches="tight")
    plt.close(fig)
    print(f"saved: {output}.png/.svg")


def plot_rdf(filename="rdf_target.xvg", output="rdf_target"):
    path = XVG_DIR / filename
    if not path.exists():
        print(f"skip: {path} not found")
        return

    r, g = load_xvg(path, ps_to_ns=False)
    fig, ax = plt.subplots(figsize=(5, 3.8))
    ax.plot(r, g, color="#762A83", lw=2.0)
    ax.set_xlabel("Distance (nm)")
    ax.set_ylabel("g(r)")
    ax.set_xlim(0, max(r))
    ax.set_ylim(0, max(g) * 1.1)
    fig.savefig(FIG_DIR / f"{output}.png", dpi=300, bbox_inches="tight")
    fig.savefig(FIG_DIR / f"{output}.svg", bbox_inches="tight")
    plt.close(fig)
    print(f"saved: {output}.png/.svg")


if __name__ == "__main__":
    plot_timeseries("temperature.xvg", "Temperature (K)", "temperature", ref=300)
    plot_timeseries("pressure.xvg", "Pressure (bar)", "pressure", ref=1)
    plot_timeseries("density.xvg", "Density (kg m^-3)", "density")
    plot_timeseries("energy.xvg", "Potential Energy (kJ mol^-1)", "energy")
    plot_rdf()
