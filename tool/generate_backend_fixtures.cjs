// Pure contract generation: does not boot Nest, read .env or call providers.
const fs = require("node:fs"),
  path = require("node:path");
const backend = path.resolve(process.argv[2] ?? "");
if (
  !fs.existsSync(path.join(backend, "src/workflows/workflow-input-contract.ts"))
)
  throw Error("Pass a backend checkout with installed frozen dependencies.");
const destination = path.resolve(__dirname, "../test/fixtures/current");
require(path.join(backend, "node_modules/ts-node")).register({
  project: path.join(backend, "tsconfig.json"),
  transpileOnly: true,
});
const { workflowTemplate, workflowStep } = require(
  path.join(backend, "src/workflows/workflow-definition"),
);
const { definitionContracts } = require(
  path.join(backend, "src/workflows/workflow-input-contract"),
);
const { toolCapabilities } = require(
  path.join(backend, "src/workflows/workflow-tools"),
);
const { WORKFLOW_TOOLS } = require(
  path.join(backend, "src/workflows/dto/workflow.dto"),
);
const {
  sessionTestOnly,
  containsSimulation,
  PROVIDER_WORKFLOW_TOOLS,
} = require(path.join(backend, "src/workflows/workflow-live-policy"));
const { presentBranding } = require(
  path.join(backend, "src/workflows/workflow-branding-options"),
);
const seed = JSON.parse(
  fs.readFileSync(
    path.resolve(__dirname, "../test/fixtures/business_session.json"),
    "utf8",
  ),
).data;
const entries = [];
function fixture(type, source) {
  const definition = workflowTemplate("Synthetic SDK contract", "blank");
  definition.settings.executionMode = source === "provider" ? "auto" : "test";
  definition.settings.resume = true;
  definition.steps = [
    workflowStep("welcome", "welcome"),
    workflowStep(type, "subject"),
    workflowStep("completion", "completion"),
  ];
  if (type === "face_comparison")
    definition.steps.splice(
      1,
      0,
      workflowStep("document_upload", "document_upload"),
      workflowStep("liveness", "liveness"),
    );
  if (type === "address")
    definition.steps.find((s) => s.id === "subject").configuration.geolocation =
      true;
  const routing = {
    executionMode: definition.settings.executionMode,
    providerChecks: source === "provider" ? [type] : [],
  };
  const contracts = definitionContracts(
      definition,
      toolCapabilities,
      true,
      routing,
    ),
    step = definition.steps.find((s) => s.id === "subject");
  const data = {
    ...seed,
    customerId: "690000000000000000000001",
    releaseId: "670100000000000000000002",
    ...routing,
    testOnly: sessionTestOnly({ ...routing, definition }),
    containsSimulatedChecks: containsSimulation(definition, routing),
    expiresAt: "2099-01-01T00:00:00.000Z",
    dataExpiresAt: "2099-04-01T00:00:00.000Z",
    dataPurgedAt: null,
    revision: 0,
    status: "active",
    accessChannel: "native",
    results: [],
    backgroundResults: [],
    providerSubmission: null,
    inputContracts: contracts,
    branding: presentBranding(definition.branding),
    settings: definition.settings,
    currentStep: { ...step, inputContract: contracts.subject },
    availableSubTools: [{ ...step, inputContract: contracts.subject }],
    draftInput: null,
    actions: {
      canSubmit: true,
      canResume: true,
      canHandoff: false,
      canRecoverEvidence: false,
    },
  };
  const file = `${type}.${source}.json`;
  fs.writeFileSync(
    path.join(destination, file),
    JSON.stringify(
      { statusCode: 200, message: "Synthetic contract fixture", data },
      null,
      2,
    ) + "\n",
  );
  entries.push({
    file,
    tool: type,
    source: contracts.subject.execution.source,
  });
}
fs.mkdirSync(destination, { recursive: true });
for (const t of WORKFLOW_TOOLS.filter(
  (t) => !["welcome", "completion"].includes(t),
))
  fixture(t, "simulated");
for (const t of PROVIDER_WORKFLOW_TOOLS) fixture(t, "provider");
fs.writeFileSync(
  path.join(destination, "manifest.json"),
  JSON.stringify(
    {
      backendCommit: process.argv[3] ?? "unknown",
      provenance:
        "Backend-generated step contracts; session envelopes and identifiers are synthetic. Provider fixtures exercise schemas, not service availability.",
      entries,
    },
    null,
    2,
  ) + "\n",
);
console.log(`Generated ${entries.length} sanitized contract snapshots.`);
