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
      requestAnimationFrame(() =>
        svgPanZoom(object, {
          controlIconsEnabled: true,
          fit: true,
          center: true,
          minZoom: 0.2,
          maxZoom: 50,
          zoomScaleSensitivity: 0.3,
        }),
      );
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
