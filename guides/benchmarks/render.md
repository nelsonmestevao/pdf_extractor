# Rendering

Renders one page to a PNG image with `render_pages/3`. Compare the medians for the
same page at different widths to see how the pixel count affects the time.

There are two inputs: the first page of the invoice, which is mostly blank, and a page of the
book, which is full of text. Every call opens the file, draws one page and packs it as a PNG.

How to read the names:

- `width` is the width of the image in pixels. `resolution` is in pixels per inch. They are two
  ways to set the same thing: on these pages, resolution 72 gives an image 612 pixels wide.
- `antialias` smooths the edges of text and lines. Compare it with the job of the same size
  without it.
- `page` renders the full page, which measures 612 by 792 points. `area` renders a box
  of 200 by 100 points on that page.

Compare `area, resolution 150` with `page, resolution 150` to keep the scale the same.
Then compare `area, width 800` with `page, width 800` to keep the output width the same.
For each pair, divide the area median by the full-page median to see how long the area
takes relative to the page.

The library draws the full page before it crops the image. When you set `width` for an
area, the library scales the full page to give the area that width. For this box at
800 pixels wide, it draws a page 2,448 pixels wide.

These numbers come from one machine at one point in time. The end of the page says
[how they were measured](#how-this-was-measured), and the [overview](overview.md) explains how to
read them. The [full HTML report](benchmarks/render/index.html) has a page with more graphs for
every scenario.

## Results



### invoice page (one table, 40 KB file)

<table>
  <tr>
    <th>Name</th>
    <th style="text-align: right">IPS</th>
    <th style="text-align: right">Average</th>
    <th style="text-align: right">Deviation</th>
    <th style="text-align: right">Median</th>
    <th style="text-align: right">99th&nbsp;%</th>
    <th style="text-align: right">Samples</th>
  </tr>

  <tr>
    <td style="white-space: nowrap">page, width 200</td>
    <td style="white-space: nowrap; text-align: right">162.96</td>
    <td style="white-space: nowrap; text-align: right">6.14 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;9.10%</td>
    <td style="white-space: nowrap; text-align: right">5.99 ms</td>
    <td style="white-space: nowrap; text-align: right">8.11 ms</td>
    <td style="white-space: nowrap; text-align: right">815</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">page, width 400</td>
    <td style="white-space: nowrap; text-align: right">99.94</td>
    <td style="white-space: nowrap; text-align: right">10.01 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;14.92%</td>
    <td style="white-space: nowrap; text-align: right">9.60 ms</td>
    <td style="white-space: nowrap; text-align: right">14.48 ms</td>
    <td style="white-space: nowrap; text-align: right">500</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">page, resolution 72</td>
    <td style="white-space: nowrap; text-align: right">68.23</td>
    <td style="white-space: nowrap; text-align: right">14.66 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;8.78%</td>
    <td style="white-space: nowrap; text-align: right">14.58 ms</td>
    <td style="white-space: nowrap; text-align: right">18.58 ms</td>
    <td style="white-space: nowrap; text-align: right">341</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">area, resolution 150</td>
    <td style="white-space: nowrap; text-align: right">48.91</td>
    <td style="white-space: nowrap; text-align: right">20.44 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;6.32%</td>
    <td style="white-space: nowrap; text-align: right">20.34 ms</td>
    <td style="white-space: nowrap; text-align: right">24.07 ms</td>
    <td style="white-space: nowrap; text-align: right">245</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">page, width 800, antialias</td>
    <td style="white-space: nowrap; text-align: right">44.97</td>
    <td style="white-space: nowrap; text-align: right">22.23 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;4.33%</td>
    <td style="white-space: nowrap; text-align: right">22.07 ms</td>
    <td style="white-space: nowrap; text-align: right">24.95 ms</td>
    <td style="white-space: nowrap; text-align: right">225</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">page, width 800</td>
    <td style="white-space: nowrap; text-align: right">41.14</td>
    <td style="white-space: nowrap; text-align: right">24.30 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;8.04%</td>
    <td style="white-space: nowrap; text-align: right">23.95 ms</td>
    <td style="white-space: nowrap; text-align: right">31.81 ms</td>
    <td style="white-space: nowrap; text-align: right">206</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">page, resolution 150</td>
    <td style="white-space: nowrap; text-align: right">17.75</td>
    <td style="white-space: nowrap; text-align: right">56.33 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;7.81%</td>
    <td style="white-space: nowrap; text-align: right">56.16 ms</td>
    <td style="white-space: nowrap; text-align: right">72.43 ms</td>
    <td style="white-space: nowrap; text-align: right">89</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">area, width 800</td>
    <td style="white-space: nowrap; text-align: right">15.07</td>
    <td style="white-space: nowrap; text-align: right">66.36 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;9.83%</td>
    <td style="white-space: nowrap; text-align: right">65.43 ms</td>
    <td style="white-space: nowrap; text-align: right">83.30 ms</td>
    <td style="white-space: nowrap; text-align: right">76</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">page, width 1600</td>
    <td style="white-space: nowrap; text-align: right">12.59</td>
    <td style="white-space: nowrap; text-align: right">79.45 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;4.48%</td>
    <td style="white-space: nowrap; text-align: right">78.61 ms</td>
    <td style="white-space: nowrap; text-align: right">91.77 ms</td>
    <td style="white-space: nowrap; text-align: right">63</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">page, resolution 300</td>
    <td style="white-space: nowrap; text-align: right">5.30</td>
    <td style="white-space: nowrap; text-align: right">188.52 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;3.87%</td>
    <td style="white-space: nowrap; text-align: right">188.33 ms</td>
    <td style="white-space: nowrap; text-align: right">212.10 ms</td>
    <td style="white-space: nowrap; text-align: right">27</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">page, resolution 300, antialias</td>
    <td style="white-space: nowrap; text-align: right">5.27</td>
    <td style="white-space: nowrap; text-align: right">189.89 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;3.39%</td>
    <td style="white-space: nowrap; text-align: right">188.05 ms</td>
    <td style="white-space: nowrap; text-align: right">206.61 ms</td>
    <td style="white-space: nowrap; text-align: right">27</td>
  </tr>

</table>

Compared with the fastest:

<table>
  <tr>
    <th>Name</th>
    <th style="text-align: right">IPS</th>
    <th style="text-align: right">Slower</th>
  </tr>
  <tr>
    <td style="white-space: nowrap">page, width 200</td>
    <td style="white-space: nowrap;text-align: right">162.96</td>
    <td>&nbsp;</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">page, width 400</td>
    <td style="white-space: nowrap; text-align: right">99.94</td>
    <td style="white-space: nowrap; text-align: right">1.63x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">page, resolution 72</td>
    <td style="white-space: nowrap; text-align: right">68.23</td>
    <td style="white-space: nowrap; text-align: right">2.39x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">area, resolution 150</td>
    <td style="white-space: nowrap; text-align: right">48.91</td>
    <td style="white-space: nowrap; text-align: right">3.33x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">page, width 800, antialias</td>
    <td style="white-space: nowrap; text-align: right">44.97</td>
    <td style="white-space: nowrap; text-align: right">3.62x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">page, width 800</td>
    <td style="white-space: nowrap; text-align: right">41.14</td>
    <td style="white-space: nowrap; text-align: right">3.96x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">page, resolution 150</td>
    <td style="white-space: nowrap; text-align: right">17.75</td>
    <td style="white-space: nowrap; text-align: right">9.18x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">area, width 800</td>
    <td style="white-space: nowrap; text-align: right">15.07</td>
    <td style="white-space: nowrap; text-align: right">10.81x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">page, width 1600</td>
    <td style="white-space: nowrap; text-align: right">12.59</td>
    <td style="white-space: nowrap; text-align: right">12.95x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">page, resolution 300</td>
    <td style="white-space: nowrap; text-align: right">5.30</td>
    <td style="white-space: nowrap; text-align: right">30.72x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">page, resolution 300, antialias</td>
    <td style="white-space: nowrap; text-align: right">5.27</td>
    <td style="white-space: nowrap; text-align: right">30.94x</td>
  </tr>

</table>


<iframe src="benchmarks/render/index_invoice_page__one_table__40_kb_file__comparison.html" title="Graphs for invoice page (one table, 40 KB file)" loading="lazy" style="width: 100%; height: 960px; border: 1px solid #ccc; background: white"></iframe>

[Open these graphs on their own page](benchmarks/render/index_invoice_page__one_table__40_kb_file__comparison.html)


### book page (full of text, 4 MB file)

<table>
  <tr>
    <th>Name</th>
    <th style="text-align: right">IPS</th>
    <th style="text-align: right">Average</th>
    <th style="text-align: right">Deviation</th>
    <th style="text-align: right">Median</th>
    <th style="text-align: right">99th&nbsp;%</th>
    <th style="text-align: right">Samples</th>
  </tr>

  <tr>
    <td style="white-space: nowrap">page, width 200</td>
    <td style="white-space: nowrap; text-align: right">101.80</td>
    <td style="white-space: nowrap; text-align: right">9.82 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;8.65%</td>
    <td style="white-space: nowrap; text-align: right">9.68 ms</td>
    <td style="white-space: nowrap; text-align: right">12.46 ms</td>
    <td style="white-space: nowrap; text-align: right">509</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">page, width 400</td>
    <td style="white-space: nowrap; text-align: right">60.30</td>
    <td style="white-space: nowrap; text-align: right">16.58 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;13.63%</td>
    <td style="white-space: nowrap; text-align: right">15.88 ms</td>
    <td style="white-space: nowrap; text-align: right">24.90 ms</td>
    <td style="white-space: nowrap; text-align: right">302</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">page, resolution 72</td>
    <td style="white-space: nowrap; text-align: right">43.40</td>
    <td style="white-space: nowrap; text-align: right">23.04 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;4.99%</td>
    <td style="white-space: nowrap; text-align: right">22.87 ms</td>
    <td style="white-space: nowrap; text-align: right">28.05 ms</td>
    <td style="white-space: nowrap; text-align: right">217</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">area, resolution 150</td>
    <td style="white-space: nowrap; text-align: right">36.03</td>
    <td style="white-space: nowrap; text-align: right">27.75 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;8.55%</td>
    <td style="white-space: nowrap; text-align: right">27.44 ms</td>
    <td style="white-space: nowrap; text-align: right">36.89 ms</td>
    <td style="white-space: nowrap; text-align: right">181</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">page, width 800, antialias</td>
    <td style="white-space: nowrap; text-align: right">31.85</td>
    <td style="white-space: nowrap; text-align: right">31.40 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;5.47%</td>
    <td style="white-space: nowrap; text-align: right">31.26 ms</td>
    <td style="white-space: nowrap; text-align: right">36.68 ms</td>
    <td style="white-space: nowrap; text-align: right">160</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">page, width 800</td>
    <td style="white-space: nowrap; text-align: right">28.56</td>
    <td style="white-space: nowrap; text-align: right">35.01 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;6.37%</td>
    <td style="white-space: nowrap; text-align: right">34.58 ms</td>
    <td style="white-space: nowrap; text-align: right">45.17 ms</td>
    <td style="white-space: nowrap; text-align: right">143</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">page, resolution 150</td>
    <td style="white-space: nowrap; text-align: right">14.63</td>
    <td style="white-space: nowrap; text-align: right">68.35 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;3.74%</td>
    <td style="white-space: nowrap; text-align: right">68.03 ms</td>
    <td style="white-space: nowrap; text-align: right">76.46 ms</td>
    <td style="white-space: nowrap; text-align: right">74</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">area, width 800</td>
    <td style="white-space: nowrap; text-align: right">10.79</td>
    <td style="white-space: nowrap; text-align: right">92.66 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;10.39%</td>
    <td style="white-space: nowrap; text-align: right">90.66 ms</td>
    <td style="white-space: nowrap; text-align: right">112.97 ms</td>
    <td style="white-space: nowrap; text-align: right">54</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">page, width 1600</td>
    <td style="white-space: nowrap; text-align: right">10.24</td>
    <td style="white-space: nowrap; text-align: right">97.62 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;2.99%</td>
    <td style="white-space: nowrap; text-align: right">97.27 ms</td>
    <td style="white-space: nowrap; text-align: right">107.16 ms</td>
    <td style="white-space: nowrap; text-align: right">52</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">page, resolution 300</td>
    <td style="white-space: nowrap; text-align: right">4.37</td>
    <td style="white-space: nowrap; text-align: right">228.90 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;2.59%</td>
    <td style="white-space: nowrap; text-align: right">228.84 ms</td>
    <td style="white-space: nowrap; text-align: right">242.76 ms</td>
    <td style="white-space: nowrap; text-align: right">22</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">page, resolution 300, antialias</td>
    <td style="white-space: nowrap; text-align: right">4.13</td>
    <td style="white-space: nowrap; text-align: right">242.20 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;4.85%</td>
    <td style="white-space: nowrap; text-align: right">239.92 ms</td>
    <td style="white-space: nowrap; text-align: right">281.44 ms</td>
    <td style="white-space: nowrap; text-align: right">21</td>
  </tr>

</table>

Compared with the fastest:

<table>
  <tr>
    <th>Name</th>
    <th style="text-align: right">IPS</th>
    <th style="text-align: right">Slower</th>
  </tr>
  <tr>
    <td style="white-space: nowrap">page, width 200</td>
    <td style="white-space: nowrap;text-align: right">101.80</td>
    <td>&nbsp;</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">page, width 400</td>
    <td style="white-space: nowrap; text-align: right">60.30</td>
    <td style="white-space: nowrap; text-align: right">1.69x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">page, resolution 72</td>
    <td style="white-space: nowrap; text-align: right">43.40</td>
    <td style="white-space: nowrap; text-align: right">2.35x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">area, resolution 150</td>
    <td style="white-space: nowrap; text-align: right">36.03</td>
    <td style="white-space: nowrap; text-align: right">2.83x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">page, width 800, antialias</td>
    <td style="white-space: nowrap; text-align: right">31.85</td>
    <td style="white-space: nowrap; text-align: right">3.2x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">page, width 800</td>
    <td style="white-space: nowrap; text-align: right">28.56</td>
    <td style="white-space: nowrap; text-align: right">3.56x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">page, resolution 150</td>
    <td style="white-space: nowrap; text-align: right">14.63</td>
    <td style="white-space: nowrap; text-align: right">6.96x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">area, width 800</td>
    <td style="white-space: nowrap; text-align: right">10.79</td>
    <td style="white-space: nowrap; text-align: right">9.43x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">page, width 1600</td>
    <td style="white-space: nowrap; text-align: right">10.24</td>
    <td style="white-space: nowrap; text-align: right">9.94x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">page, resolution 300</td>
    <td style="white-space: nowrap; text-align: right">4.37</td>
    <td style="white-space: nowrap; text-align: right">23.3x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">page, resolution 300, antialias</td>
    <td style="white-space: nowrap; text-align: right">4.13</td>
    <td style="white-space: nowrap; text-align: right">24.66x</td>
  </tr>

</table>


<iframe src="benchmarks/render/index_book_page__full_of_text__4_mb_file__comparison.html" title="Graphs for book page (full of text, 4 MB file)" loading="lazy" style="width: 100%; height: 960px; border: 1px solid #ccc; background: white"></iframe>

[Open these graphs on their own page](benchmarks/render/index_book_page__full_of_text__4_mb_file__comparison.html)



## How this was measured

| | |
| --- | --- |
| Date | 2026-12-24 03:17 UTC |
| Commit | f7d59b7 |
| Machine | AMD Ryzen 5 3600X 6-Core Processor, 8 cores, 23.47 GB memory |
| System | Linux 6.18.66 |
| Elixir | 1.20.5 on Erlang/OTP 29.2 |
| Python | 3.15.3 |
| pdfplumber | 0.11.11 |
| Mode | full |
| Run times | 2 s of warmup and 5 s of measurement per scenario, 2 min 36 s in total |
| Load | 6.17 at the start and 7.36 at the end (1-minute average) |