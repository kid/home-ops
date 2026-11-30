// Mounts each `.diagram` div's SVG for the site's colour scheme
// (`data-dark`/`data-light`, written by modules/flake/diagrams.nix) in an
// <object>, under svg-pan-zoom: wheel or pinch to zoom, drag to pan.
(() => {
  const variant = () =>
    document.body.getAttribute("data-md-color-scheme") === "slate" ? "dark" : "light";

  const mount = (el) => {
    const src = el.dataset[variant()];
    if (el.dataset.mounted === src) return;
    el.dataset.mounted = src;

    const object = document.createElement("object");
    object.type = "image/svg+xml";
    object.data = src;
    object.addEventListener("load", () => {
      const svg = object.contentDocument.documentElement;
      // mermaid caps the SVG at its natural width; let it fill the frame,
      // and size the frame to the graph (clamped in CSS).
      svg.style.maxWidth = "none";
      const { width, height } = svg.viewBox.baseVal;
      object.style.aspectRatio = `${width} / ${height}`;
      requestAnimationFrame(() => {
        svgPanZoom(object, {
          controlIconsEnabled: true,
          fit: true,
          center: true,
          minZoom: 0.2,
          maxZoom: 50,
          zoomScaleSensitivity: 0.3,
        });
        // svg-pan-zoom draws its controls black on white; use the site's
        // colours (the SVG document doesn't inherit the page's CSS).
        const page = getComputedStyle(document.body);
        const style = svg.ownerDocument.createElementNS("http://www.w3.org/2000/svg", "style");
        style.textContent = `
          #svg-pan-zoom-controls .svg-pan-zoom-control { fill: ${page.getPropertyValue("--md-default-fg-color")}; fill-opacity: 0.7; }
          #svg-pan-zoom-controls .svg-pan-zoom-control:hover { fill: ${page.getPropertyValue("--md-accent-fg-color")}; fill-opacity: 1; }
          #svg-pan-zoom-controls .svg-pan-zoom-control-background { fill: ${page.getPropertyValue("--md-default-bg-color--light")}; fill-opacity: 0.9; }
        `;
        svg.appendChild(style);
      });
    });

    const open = document.createElement("a");
    open.className = "diagram-open";
    open.href = src;
    open.target = "_blank";
    open.textContent = "Open full size";

    el.replaceChildren(object, open);
  };

  const mountAll = () => document.querySelectorAll(".diagram").forEach(mount);

  document$.subscribe(mountAll);
  new MutationObserver(mountAll).observe(document.body, {
    attributes: true,
    attributeFilter: ["data-md-color-scheme"],
  });
})();
