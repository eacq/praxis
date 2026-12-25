import { readFileSync } from "node:fs";
import { resolve } from "node:path";

const stylesPath = resolve(process.cwd(), "ui/src/styles.css");
const styles = readFileSync(stylesPath, "utf8");
const failures = [];
const check = (name, condition) => { if (!condition) failures.push(name); };

check("stylesheet is non-trivial", styles.length > 1000);
check("board scroll clips horizontal overflow", /\.board-scroll\s*\{[^}]*overflow:\s*auto/.test(styles));
check("inspector hides horizontal overflow", /\.execution-inspector\s*\{[^}]*overflow-x:\s*hidden/.test(styles));
check("board collapses to single column", /\.work-board\s*\{\s*min-width:\s*0;\s*grid-template-columns:\s*1fr;/.test(styles));
check("board uses the 720px breakpoint", styles.includes("@media (max-width: 720px)"));
check("command console bounds width", /\.command-console\s*\{[^}]*width:\s*min\(700px,\s*100%\)/.test(styles));
check("command console bounds height", /\.command-console\s*\{[^}]*max-height:\s*min\(720px,\s*calc\(100vh/.test(styles));
for (const breakpoint of ["375px", "560px", "720px", "900px"]) {
  check(`declares breakpoint ${breakpoint}`, styles.includes(`max-width: ${breakpoint}`));
}
check("board scroll never uses 100vw", !/\.board-scroll\s*\{[^}]*width:\s*100vw/.test(styles));
check("primary content never uses 100vw", !/\.primary-content\s*\{[^}]*width:\s*100vw/.test(styles));

if (failures.length > 0) {
  for (const failure of failures) console.error("FAIL responsive contract: " + failure);
  process.exit(1);
}
console.log("responsive contract ok: " + stylesPath);