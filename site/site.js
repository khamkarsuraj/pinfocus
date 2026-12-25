// Pinfocus site: nav shadow, tab lists (Settings explorer, onboarding stepper),
// scroll reveal, and hiding images that fail to load so the gradient shows instead.
// Everything on the page works without this file.
(function () {
  "use strict";

  var reduceMotion = window.matchMedia("(prefers-reduced-motion: reduce)").matches;

  // Nav: shadow once scrolled
  var nav = document.querySelector(".nav");
  if (nav) {
    var onScroll = function () {
      nav.classList.toggle("is-scrolled", window.scrollY > 8);
    };
    window.addEventListener("scroll", onScroll, { passive: true });
    onScroll();
  }

  // Tab lists: click or arrow keys select, roving tabindex, no page jump
  document.querySelectorAll("[data-tabs]").forEach(function (root) {
    var tabs = Array.prototype.slice.call(root.querySelectorAll('[role="tab"]'));

    var select = function (tab, focus) {
      tabs.forEach(function (t) {
        var on = t === tab;
        t.setAttribute("aria-selected", on ? "true" : "false");
        t.tabIndex = on ? 0 : -1;
        document.getElementById(t.getAttribute("aria-controls")).hidden = !on;
      });
      if (focus) {
        tab.focus();
        tab.scrollIntoView({ block: "nearest", inline: "center", behavior: reduceMotion ? "auto" : "smooth" });
      }
    };

    tabs.forEach(function (tab, i) {
      tab.addEventListener("click", function () { select(tab, false); });
      tab.addEventListener("keydown", function (e) {
        var next;
        if (e.key === "ArrowRight" || e.key === "ArrowDown") next = tabs[(i + 1) % tabs.length];
        else if (e.key === "ArrowLeft" || e.key === "ArrowUp") next = tabs[(i - 1 + tabs.length) % tabs.length];
        else if (e.key === "Home") next = tabs[0];
        else if (e.key === "End") next = tabs[tabs.length - 1];
        if (!next) return;
        e.preventDefault();
        select(next, true);
      });
    });
  });

  // Hidden tab panels keep their lazy images from loading; fetch them once the
  // tab list is within 600 px of the viewport, so the first click shows no gap
  var eager = function (root) {
    root.querySelectorAll("img[loading='lazy']").forEach(function (img) { img.loading = "eager"; });
  };
  var tabRoots = document.querySelectorAll("[data-tabs]");

  // Scroll reveal: opacity and a 12 px rise, once, unless motion is reduced
  var reveals = document.querySelectorAll(".reveal");
  if (!("IntersectionObserver" in window)) {
    reveals.forEach(function (el) { el.classList.add("is-visible"); });
    tabRoots.forEach(eager);
  } else {
    var near = new IntersectionObserver(function (entries) {
      entries.forEach(function (entry) {
        if (!entry.isIntersecting) return;
        eager(entry.target);
        near.unobserve(entry.target);
      });
    }, { rootMargin: "600px 0px" });
    tabRoots.forEach(function (el) { near.observe(el); });

    if (reduceMotion) {
      reveals.forEach(function (el) { el.classList.add("is-visible"); });
    } else {
      var io = new IntersectionObserver(function (entries) {
        entries.forEach(function (entry) {
          if (!entry.isIntersecting) return;
          entry.target.classList.add("is-visible");
          io.unobserve(entry.target);
        });
      }, { rootMargin: "0px 0px -8% 0px" });
      reveals.forEach(function (el) { io.observe(el); });
    }
  }

  // A screenshot that fails to load leaves the frame's gradient instead of a broken icon
  document.querySelectorAll(".device__screen img").forEach(function (img) {
    img.addEventListener("error", function () { img.classList.add("is-missing"); });
  });
})();
