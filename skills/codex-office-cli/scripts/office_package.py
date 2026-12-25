"""Read-only relationship and media checks for the Office intake pipeline.

Reads the selected ZIP in memory. Never unpacks files, launches Office, opens an
external link, evaluates a formula, or counts unreferenced files as delivered.
"""
from __future__ import annotations

import hashlib
import posixpath
from urllib.parse import unquote
from xml.etree import ElementTree as ET
from zipfile import ZipFile

R = "{http://schemas.openxmlformats.org/officeDocument/2006/relationships}"
PKG = "{http://schemas.openxmlformats.org/package/2006/relationships}"
CONTENT = "{http://schemas.openxmlformats.org/package/2006/content-types}"
OFFICE_ROOTS = {
    "word": ("word/document.xml", "{http://schemas.openxmlformats.org/wordprocessingml/2006/main}document"),
    "excel": ("xl/workbook.xml", "{http://schemas.openxmlformats.org/spreadsheetml/2006/main}workbook"),
    "presentation": ("ppt/presentation.xml", "{http://schemas.openxmlformats.org/presentationml/2006/main}presentation"),
}


def resolve_target(owner: str, target: str) -> str:
    raw = unquote(target.partition("#")[0]).replace("\\", "/")
    if not raw or ":" in raw or raw.startswith("//"):
        raise ValueError("invalid_internal_target")
    value = posixpath.normpath(posixpath.join(posixpath.dirname(owner), raw)).lstrip("/")
    if value == ".." or value.startswith("../"):
        raise ValueError("invalid_internal_target")
    return value


def read_xml(archive: ZipFile, name: str) -> ET.Element:
    raw = archive.read(name)
    if b"<!DOCTYPE" in raw or b"<!ENTITY" in raw:
        raise ValueError("unsupported_xml_declaration")
    return ET.fromstring(raw)


class OfficePackage:
    def __init__(self, archive: ZipFile, family: str):
        self.archive = archive
        names = archive.namelist()
        self.names = set(names)
        if len(self.names) != len(names):
            raise ValueError("duplicate_office_part")
        main, expected_tag = OFFICE_ROOTS[family]
        if not {"[Content_Types].xml", "_rels/.rels", main} <= self.names:
            raise ValueError("incomplete_office_package")
        types = read_xml(archive, "[Content_Types].xml")
        if types.tag != CONTENT + "Types":
            raise ValueError("missing_office_content_types")
        self.overrides = {unquote(e.get("PartName", "")).lstrip("/"): e.get("ContentType", "")
                          for e in types.findall(CONTENT + "Override")}
        self.defaults = {e.get("Extension", "").lower(): e.get("ContentType", "")
                         for e in types.findall(CONTENT + "Default")}
        self.links = {}
        self.media = []
        self.external_images = 0
        self.main = main
        primary = [target for role, target in self.relationships("").values() if role == "officeDocument"]
        if primary != [main] or self.xml(main).tag != expected_tag or not self.content_type(main):
            raise ValueError("invalid_office_document_root")
        self.inspect_reachable()

    def xml(self, part):
        return read_xml(self.archive, part)

    def content_type(self, name: str) -> str:
        return self.overrides.get(name, self.defaults.get(name.rpartition(".")[2].lower(), ""))

    def relationships(self, part: str) -> dict:
        if part in self.links:
            return self.links[part]
        folder, leaf = posixpath.split(part)
        rels = posixpath.join(folder, "_rels", leaf + ".rels")
        result = {}
        if rels in self.names:
            root = self.xml(rels)
            if root.tag != PKG + "Relationships":
                raise ValueError("invalid_relationships")
            for rel in root.findall(PKG + "Relationship"):
                key, kind = rel.get("Id"), rel.get("Type", "").rsplit("/", 1)[-1]
                if not key or key in result or not kind or not rel.get("Target"):
                    raise ValueError("invalid_relationship_id")
                if rel.get("TargetMode") == "External":
                    result[key] = (kind, None)
                    continue
                name = resolve_target(part, rel.get("Target"))
                if name not in self.names:
                    raise ValueError(f"missing_{kind}_part")
                result[key] = (kind, name)
        self.links[part] = result
        return result

    def require(self, part: str, key: str, kind: str) -> str:
        role, target = self.relationships(part).get(key, ("", None))
        if role != kind or not target:
            raise ValueError(f"missing_{kind}_relationship")
        return target

    def inspect_reachable(self):
        pending, seen = [self.main], set()
        hashes = {}
        while pending:
            owner = pending.pop()
            if owner in seen:
                continue
            seen.add(owner)
            refs = self.relationships(owner)
            pending.extend(target for role, target in refs.values()
                           if target and role != "image" and target.endswith(".xml"))
            xml = self.xml(owner)
            for node in xml.iter():
                if node.tag.rsplit("}", 1)[-1] not in ("blip", "svgBlip", "imagedata"):
                    continue
                embed = node.get(R + "embed") or node.get(R + "id")
                link = node.get(R + "link")
                if link and not embed:
                    if refs.get(link) != ("image", None):
                        raise ValueError("invalid_linked_image")
                    self.external_images += 1
                    continue
                if not embed:
                    raise ValueError("missing_image_reference")
                target = self.require(owner, embed, "image")
                if not self.content_type(target).startswith("image/") or not self.archive.getinfo(target).file_size:
                    raise ValueError("invalid_image_part")
                if target not in hashes:
                    hasher = hashlib.sha256()
                    with self.archive.open(target) as stream:
                        header = stream.read(16)
                        magic = {"image/png": b"\x89PNG\r\n\x1a\n", "image/jpeg": b"\xff\xd8\xff", "image/gif": b"GIF8"}
                        if not header.startswith(magic.get(self.content_type(target), b"")):
                            raise ValueError("invalid_image_header")
                        hasher.update(header)
                        for data in iter(lambda: stream.read(1024 * 128), b""):
                            hasher.update(data)
                    hashes[target] = hasher.hexdigest()
                self.media.append({"owner": owner, "part": target, "sha256": hashes[target], "relationship": embed})

    def ordered_parts(self, nodes, role):
        parts = [self.require(self.main, n.get(R + "id"), role) for n in nodes]
        if not parts or len(parts) != len(set(parts)):
            raise ValueError(f"invalid_{role}_order")
        declared = {target for kind, target in self.relationships(self.main).values() if kind == role}
        if set(parts) != declared:
            raise ValueError(f"unlisted_{role}_part")
        return parts

    def report(self):
        return {"main": self.main, "embedded_images": self.media, "embedded_count": len(self.media),
                "external_only_count": self.external_images}
