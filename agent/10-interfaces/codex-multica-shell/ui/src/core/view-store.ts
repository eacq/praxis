import { create } from "zustand";
import { createJSONStorage, persist } from "zustand/middleware";
import type { WorkflowStatus } from "./workspace";

export type WorkspaceView = "board" | "activity" | "team" | "units" | "errors" | "inbox" | "optimization" | "search";
export type InspectorTab = "overview" | "attempts" | "resources" | "terminology";
export type ThemeMode = "light" | "dark";

export function resolveInitialTheme(stored: string | null, prefersDark: boolean): ThemeMode {
  if (stored === "light" || stored === "dark") return stored;
  return prefersDark ? "dark" : "light";
}

interface ViewState {
  activeView: WorkspaceView;
  selectedWorkItemId: string | null;
  inspectorTab: InspectorTab;
  theme: ThemeMode;
  sidebarCollapsed: boolean;
  search: string;
  sidebarWidth: number;
  inspectorWidth: number;
  boardOrder: Partial<Record<WorkflowStatus, string[]>>;
  setActiveView: (view: WorkspaceView) => void;
  selectWorkItem: (id: string | null) => void;
  setInspectorTab: (tab: InspectorTab) => void;
  setTheme: (theme: ThemeMode) => void;
  setSidebarCollapsed: (collapsed: boolean) => void;
  setSearch: (search: string) => void;
  setSidebarWidth: (width: number) => void;
  setInspectorWidth: (width: number) => void;
  setBoardOrder: (status: WorkflowStatus, ids: string[]) => void;
}

const validViews = new Set<WorkspaceView>(["board", "activity", "team", "units", "errors", "inbox", "optimization", "search"]);
const validInspectorTabs = new Set<InspectorTab>(["overview", "attempts", "resources", "terminology"]);

export const useViewStore = create<ViewState>()(
  persist(
    (set) => ({
      activeView: "board",
      selectedWorkItemId: null,
      inspectorTab: "overview",
      theme: "light",
      sidebarCollapsed: false,
      search: "",
      sidebarWidth: 236,
      inspectorWidth: 310,
      boardOrder: {},
      setActiveView: (activeView) => set({ activeView }),
      selectWorkItem: (selectedWorkItemId) => set({ selectedWorkItemId }),
      setInspectorTab: (inspectorTab) => set({ inspectorTab }),
      setTheme: (theme) => set({ theme }),
      setSidebarCollapsed: (sidebarCollapsed) => set({ sidebarCollapsed }),
      setSearch: (search) => set({ search }),
      setSidebarWidth: (sidebarWidth) => set({ sidebarWidth: Math.max(190, Math.min(360, Math.round(sidebarWidth))) }),
      setInspectorWidth: (inspectorWidth) => set({ inspectorWidth: Math.max(280, Math.min(520, Math.round(inspectorWidth))) }),
      setBoardOrder: (status, ids) => set((state) => ({ boardOrder: { ...state.boardOrder, [status]: ids } })),
    }),
    {
      name: "codex_multica_workspace_ui",
      version: 1,
      storage: createJSONStorage(() => localStorage),
      partialize: ({ activeView, selectedWorkItemId, inspectorTab, theme, sidebarCollapsed, sidebarWidth, inspectorWidth, boardOrder }) => ({
        activeView,
        selectedWorkItemId,
        inspectorTab,
        theme,
        sidebarCollapsed,
        sidebarWidth,
        inspectorWidth,
        boardOrder,
      }),
      merge: (persisted, current) => {
        const candidate = persisted && typeof persisted === "object" ? (persisted as Partial<ViewState>) : {};
        return {
          ...current,
          activeView: validViews.has(candidate.activeView as WorkspaceView)
            ? (candidate.activeView as WorkspaceView)
            : current.activeView,
          selectedWorkItemId:
            typeof candidate.selectedWorkItemId === "string" ? candidate.selectedWorkItemId : null,
          inspectorTab: validInspectorTabs.has(candidate.inspectorTab as InspectorTab)
            ? (candidate.inspectorTab as InspectorTab)
            : current.inspectorTab,
          theme: candidate.theme === "dark" ? "dark" : "light",
          sidebarCollapsed: candidate.sidebarCollapsed === true,
          sidebarWidth: typeof candidate.sidebarWidth === "number" ? Math.max(190, Math.min(360, candidate.sidebarWidth)) : current.sidebarWidth,
          inspectorWidth: typeof candidate.inspectorWidth === "number" ? Math.max(280, Math.min(520, candidate.inspectorWidth)) : current.inspectorWidth,
          boardOrder: candidate.boardOrder && typeof candidate.boardOrder === "object" ? candidate.boardOrder : current.boardOrder,
        };
      },
    },
  ),
);
