
import os
import html
from html.parser import HTMLParser

import markdown

from reportlab.lib import colors
from reportlab.lib.enums import TA_LEFT, TA_CENTER
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import getSampleStyleSheet, ParagraphStyle
from reportlab.lib.units import mm
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.platypus import (
    SimpleDocTemplate,
    Paragraph,
    Spacer,
    Table,
    TableStyle,
    Preformatted,
    HRFlowable,
)


ROOT_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

MARKDOWN_FILE = os.path.join(
    ROOT_DIR, "audit", "report", "FINAL-AUDIT-REPORT.md"
)

PDF_FILE = os.path.join(
    ROOT_DIR, "audit", "report", "FINAL-AUDIT-REPORT.pdf"
)

# Register Windows Arial fonts for Unicode support.
FONT_DIR = r"C:\Windows\Fonts"

pdfmetrics.registerFont(
    TTFont("Arial", os.path.join(FONT_DIR, "arial.ttf"))
)

pdfmetrics.registerFont(
    TTFont("Arial-Bold", os.path.join(FONT_DIR, "arialbd.ttf"))
)

# Allow bold text to use the registered bold font.
pdfmetrics.registerFontFamily(
    "Arial",
    normal="Arial",
    bold="Arial-Bold",
    italic="Arial",
    boldItalic="Arial-Bold",
)

styles = getSampleStyleSheet()

styles.add(ParagraphStyle(
    name="ReportTitle",
    parent=styles["Title"],
    fontName="Arial-Bold",
    fontSize=22,
    leading=28,
    alignment=TA_CENTER,
    textColor=colors.HexColor("#17365D"),
    spaceAfter=18,
))

styles.add(ParagraphStyle(
    name="ReportH1",
    parent=styles["Heading1"],
    fontName="Arial-Bold",
    fontSize=17,
    leading=21,
    textColor=colors.HexColor("#17365D"),
    spaceBefore=16,
    spaceAfter=10,
    keepWithNext=True,
))

styles.add(ParagraphStyle(
    name="ReportH2",
    parent=styles["Heading2"],
    fontName="Arial-Bold",
    fontSize=13,
    leading=17,
    textColor=colors.HexColor("#24527A"),
    spaceBefore=12,
    spaceAfter=7,
    keepWithNext=True,
))

styles.add(ParagraphStyle(
    name="ReportH3",
    parent=styles["Heading3"],
    fontName="Arial-Bold",
    fontSize=11,
    leading=14,
    textColor=colors.HexColor("#333333"),
    spaceBefore=9,
    spaceAfter=5,
    keepWithNext=True,
))

styles.add(ParagraphStyle(
    name="ReportBody",
    parent=styles["BodyText"],
    fontName="Arial",
    fontSize=9,
    leading=13,
    alignment=TA_LEFT,
    spaceAfter=7,
))

styles.add(ParagraphStyle(
    name="ReportBullet",
    parent=styles["BodyText"],
    fontName="Arial",
    fontSize=9,
    leading=12,
    leftIndent=14,
    firstLineIndent=-9,
    spaceAfter=4,
))

styles.add(ParagraphStyle(
    name="ReportCode",
    fontName="Arial",
    fontSize=8,
    leading=11,
    leftIndent=8,
    rightIndent=8,
    backColor=colors.HexColor("#F2F4F7"),
    borderPadding=6,
    spaceBefore=5,
    spaceAfter=8,
))

styles.add(ParagraphStyle(
    name="ReportTable",
    parent=styles["BodyText"],
    fontName="Arial",
    fontSize=7.5,
    leading=10,
))


class MarkdownPDFParser(HTMLParser):

    def __init__(self):
        super().__init__(convert_charrefs=True)

        self.story = []
        self.buffer = []
        self.pre_buffer = []
        self.in_pre = False
        self.heading = None
        self.list_stack = []
        self.in_table = False
        self.table_rows = []
        self.current_row = []
        self.in_cell = False
        self.cell_buffer = []
        self.cell_is_header = False

    def flush_paragraph(self):
        content = "".join(self.buffer).strip()
        self.buffer = []

        if content:
            if self.heading:
                style_name = {
                    "h1": "ReportTitle",
                    "h2": "ReportH1",
                    "h3": "ReportH2",
                    "h4": "ReportH3",
                    "h5": "ReportH3",
                    "h6": "ReportH3",
                }.get(self.heading, "ReportBody")

                self.story.append(
                    Paragraph(content, styles[style_name])
                )
                self.heading = None

            else:
                self.story.append(
                    Paragraph(content, styles["ReportBody"])
                )

    def handle_starttag(self, tag, attrs):

        if self.in_pre:
            return

        if tag in ("h1", "h2", "h3", "h4", "h5", "h6"):
            self.flush_paragraph()
            self.heading = tag

        elif tag == "p":
            self.flush_paragraph()

        elif tag == "br":
            self.buffer.append("<br/>")

        elif tag in ("strong", "b"):
            self.buffer.append("<b>")

        elif tag in ("em", "i"):
            self.buffer.append("<i>")

        elif tag == "code":
            self.buffer.append(
                '<font name="Arial" size="8">'
            )

        elif tag == "a":
            href = dict(attrs).get("href", "")

            if href.startswith(("http://", "https://", "mailto:")):
                safe_href = html.escape(href, quote=True)
                self.buffer.append(
                    f'<link href="{safe_href}" color="blue">'
                )

        elif tag == "pre":
            self.flush_paragraph()
            self.in_pre = True
            self.pre_buffer = []

        elif tag in ("ul", "ol"):
            self.flush_paragraph()
            self.list_stack.append({
                "type": tag,
                "count": 0,
            })

        elif tag == "li":
            self.flush_paragraph()

        elif tag == "hr":
            self.flush_paragraph()
            self.story.append(Spacer(1, 4))

            self.story.append(HRFlowable(
                width="100%",
                thickness=0.6,
                color=colors.HexColor("#B7C9D6"),
            ))

            self.story.append(Spacer(1, 8))

        elif tag == "table":
            self.flush_paragraph()
            self.in_table = True
            self.table_rows = []

        elif tag == "tr":
            self.current_row = []

        elif tag in ("td", "th"):
            self.in_cell = True
            self.cell_buffer = []
            self.cell_is_header = tag == "th"

    def handle_endtag(self, tag):

        if self.in_pre:
            if tag == "pre":
                code = "".join(self.pre_buffer)

                self.story.append(
                    Preformatted(
                        code,
                        styles["ReportCode"],
                        maxLineLength=100,
                    )
                )

                self.in_pre = False
                self.pre_buffer = []

            return

        if tag in ("h1", "h2", "h3", "h4", "h5", "h6", "p"):
            self.flush_paragraph()

        elif tag in ("strong", "b"):
            self.buffer.append("</b>")

        elif tag in ("em", "i"):
            self.buffer.append("</i>")

        elif tag == "code":
            self.buffer.append("</font>")

        elif tag == "a":
            self.buffer.append("</link>")

        elif tag == "li":
            content = "".join(self.buffer).strip()
            self.buffer = []

            if content and self.list_stack:
                current_list = self.list_stack[-1]

                if current_list["type"] == "ol":
                    current_list["count"] += 1
                    bullet = f'{current_list["count"]}.'
                else:
                    bullet = "•"

                self.story.append(
                    Paragraph(
                        content,
                        styles["ReportBullet"],
                        bulletText=bullet,
                    )
                )

        elif tag in ("ul", "ol"):
            self.flush_paragraph()

            if self.list_stack:
                self.list_stack.pop()

        elif tag in ("td", "th"):
            content = "".join(self.cell_buffer).strip()

            cell_style = ParagraphStyle(
                "TableHeader" if self.cell_is_header else "TableCell",
                parent=styles["ReportTable"],
                fontName="Arial-Bold" if self.cell_is_header else "Arial",
                textColor=colors.white if self.cell_is_header else colors.black,
            )

            self.current_row.append(
                Paragraph(content or " ", cell_style)
            )

            self.in_cell = False
            self.cell_buffer = []

        elif tag == "tr":
            if self.current_row:
                self.table_rows.append(self.current_row)

            self.current_row = []

        elif tag == "table":
            self.in_table = False

            if self.table_rows:
                column_count = max(
                    len(row) for row in self.table_rows
                )

                normalized_rows = [
                    row + [""] * (column_count - len(row))
                    for row in self.table_rows
                ]

                available_width = A4[0] - 36 * mm

                table = Table(
                    normalized_rows,
                    colWidths=[
                        available_width / column_count
                    ] * column_count,
                    repeatRows=1,
                    hAlign="LEFT",
                )

                table.setStyle(TableStyle([
                    ("BACKGROUND", (0, 0), (-1, 0),
                     colors.HexColor("#17365D")),
                    ("TEXTCOLOR", (0, 0), (-1, 0), colors.white),
                    ("GRID", (0, 0), (-1, -1), 0.4,
                     colors.HexColor("#B7C9D6")),
                    ("VALIGN", (0, 0), (-1, -1), "TOP"),
                    ("LEFTPADDING", (0, 0), (-1, -1), 5),
                    ("RIGHTPADDING", (0, 0), (-1, -1), 5),
                    ("TOPPADDING", (0, 0), (-1, -1), 5),
                    ("BOTTOMPADDING", (0, 0), (-1, -1), 5),
                    ("ROWBACKGROUNDS", (0, 1), (-1, -1),
                     [colors.white, colors.HexColor("#F4F7FA")]),
                ]))

                self.story.append(Spacer(1, 6))
                self.story.append(table)
                self.story.append(Spacer(1, 10))

            self.table_rows = []

    def handle_data(self, data):

        if self.in_pre:
            self.pre_buffer.append(data)
            return

        escaped = html.escape(data, quote=False)

        if self.in_cell:
            self.cell_buffer.append(escaped)
        else:
            self.buffer.append(escaped)

    def close(self):
        super().close()

        if not self.in_pre:
            self.flush_paragraph()


def add_page_number(canvas, document):

    canvas.saveState()

    page_width, _ = A4

    canvas.setStrokeColor(
        colors.HexColor("#B7C9D6")
    )

    canvas.setLineWidth(0.5)

    canvas.line(
        18 * mm,
        15 * mm,
        page_width - 18 * mm,
        15 * mm,
    )

    canvas.setFont("Arial", 8)
    canvas.setFillColor(
        colors.HexColor("#666666")
    )

    canvas.drawString(
        18 * mm,
        10 * mm,
        "Solvent - EcoLend Security Audit",
    )

    canvas.drawRightString(
        page_width - 18 * mm,
        10 * mm,
        f"Page {document.page}",
    )

    canvas.restoreState()


def generate_pdf():

    if not os.path.isfile(MARKDOWN_FILE):
        raise FileNotFoundError(
            f"Markdown report not found: {MARKDOWN_FILE}"
        )

    with open(
        MARKDOWN_FILE,
        "r",
        encoding="utf-8",
    ) as file:
        markdown_text = file.read()

    html_content = markdown.markdown(
        markdown_text,
        extensions=[
            "tables",
            "fenced_code",
            "sane_lists",
            "nl2br",
        ],
    )

    parser = MarkdownPDFParser()
    parser.feed(html_content)
    parser.close()

    document = SimpleDocTemplate(
        PDF_FILE,
        pagesize=A4,
        rightMargin=18 * mm,
        leftMargin=18 * mm,
        topMargin=20 * mm,
        bottomMargin=22 * mm,
        title="Solvent - EcoLend Security Audit Report",
        author="Solvent Audit Team",
    )

    document.build(
        parser.story,
        onFirstPage=add_page_number,
        onLaterPages=add_page_number,
    )

    print("PDF generated successfully.")
    print(f"Output: {PDF_FILE}")
    print(
        f"Report size: {os.path.getsize(PDF_FILE):,} bytes"
    )


if __name__ == "__main__":

    try:
        generate_pdf()

    except Exception as error:
        print(f"PDF generation failed: {error}")
        raise

