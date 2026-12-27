/* Own addition, not part of Pi-hole: shows the processor temperature in the side bar.
 * Pi-hole measures it (/api/info/sensors) but its website does not show it.
 * Unit and limit are Pi-hole settings: webserver.api.temp.unit and webserver.api.temp.limit. Red means above the limit. */
(function () {
  "use strict";

  const EVERY = 20_000;
  const box = document.getElementById("temperature");
  if (!box) return;

  function draw(sensors) {
    const known = sensors && typeof sensors.cpu_temp === "number";
    const unit = known && sensors.unit !== "K" ? "°" + sensors.unit : "K";
    const hot = known && sensors.cpu_temp > sensors.hot_limit;
    const icon = document.createElement("i");
    icon.className =
      "fa fa-fw fa-temperature-" + (hot ? "high text-red" : "half text-green-light");
    box.replaceChildren(
      icon,
      "\u00A0\u00A0Temp:\u00A0" + (known ? sensors.cpu_temp.toFixed(1) + "\u2009" + unit : "n/a")
    );
    box.title = known
      ? "Processor temperature, limit " + sensors.hot_limit + " " + unit
      : "This computer reports no processor temperature";
  }

  async function update() {
    try {
      const token = document.querySelector('meta[name="csrf-token"]');
      const reply = await fetch(document.body.dataset.apiurl + "/info/sensors", {
        headers: { "X-CSRF-TOKEN": token ? token.content : "" },
      });
      draw(reply.ok ? (await reply.json()).sensors : null);
    } catch {
      draw(null);
    }

    setTimeout(update, EVERY);
  }

  update();
})();
