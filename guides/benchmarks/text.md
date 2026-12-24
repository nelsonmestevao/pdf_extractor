# Text extraction options

Shows what the options of `extract_text/3` cost. Compare each option with "default" on the
same page. Subtract the default median from the option's median to get the change in time.

- **default**: the page number and no options.
- **layout: true**: keeps the position of the text by padding it with spaces and blank lines.
- **one area**: only the top band of the page, the first of the four areas below.
- **four areas**: the page cut into four bands, from top to bottom. No band cuts through a line,
  so together they return the same text as "default".
- **whole page as an area**: one area as large as the page. It returns the same text as
  "default".

There are two inputs. The sparse page is page 0 of `fatura.pdf`, an invoice with 12 short lines
(275 characters). The dense page is page 5 of `frankenstein-mary-shelley.pdf`, a full page of
prose with 37 lines (2,623 characters). Page numbers start at 0.

Even for a small area, pdfplumber reads and lays out the whole page before it selects the
text in the box.

These numbers come from one machine at one point in time. The end of the page says
[how they were measured](#how-this-was-measured), and the [overview](overview.md) explains how to
read them. The [full HTML report](benchmarks/text/index.html) has a page with more graphs for
every scenario.

## Results



### sparse page (invoice, 275 characters)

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
    <td style="white-space: nowrap">one area</td>
    <td style="white-space: nowrap; text-align: right">36.17</td>
    <td style="white-space: nowrap; text-align: right">27.65 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;7.59%</td>
    <td style="white-space: nowrap; text-align: right">26.94 ms</td>
    <td style="white-space: nowrap; text-align: right">36.34 ms</td>
    <td style="white-space: nowrap; text-align: right">543</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">whole page as an area</td>
    <td style="white-space: nowrap; text-align: right">35.87</td>
    <td style="white-space: nowrap; text-align: right">27.88 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;8.38%</td>
    <td style="white-space: nowrap; text-align: right">27.10 ms</td>
    <td style="white-space: nowrap; text-align: right">36.19 ms</td>
    <td style="white-space: nowrap; text-align: right">538</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">default</td>
    <td style="white-space: nowrap; text-align: right">35.77</td>
    <td style="white-space: nowrap; text-align: right">27.96 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;7.43%</td>
    <td style="white-space: nowrap; text-align: right">27.24 ms</td>
    <td style="white-space: nowrap; text-align: right">34.80 ms</td>
    <td style="white-space: nowrap; text-align: right">537</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">layout: true</td>
    <td style="white-space: nowrap; text-align: right">35.17</td>
    <td style="white-space: nowrap; text-align: right">28.44 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;12.48%</td>
    <td style="white-space: nowrap; text-align: right">27.33 ms</td>
    <td style="white-space: nowrap; text-align: right">45.70 ms</td>
    <td style="white-space: nowrap; text-align: right">528</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">four areas</td>
    <td style="white-space: nowrap; text-align: right">34.63</td>
    <td style="white-space: nowrap; text-align: right">28.88 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;7.96%</td>
    <td style="white-space: nowrap; text-align: right">28.26 ms</td>
    <td style="white-space: nowrap; text-align: right">35.58 ms</td>
    <td style="white-space: nowrap; text-align: right">520</td>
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
    <td style="white-space: nowrap">one area</td>
    <td style="white-space: nowrap;text-align: right">36.17</td>
    <td>&nbsp;</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">whole page as an area</td>
    <td style="white-space: nowrap; text-align: right">35.87</td>
    <td style="white-space: nowrap; text-align: right">1.01x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">default</td>
    <td style="white-space: nowrap; text-align: right">35.77</td>
    <td style="white-space: nowrap; text-align: right">1.01x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">layout: true</td>
    <td style="white-space: nowrap; text-align: right">35.17</td>
    <td style="white-space: nowrap; text-align: right">1.03x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">four areas</td>
    <td style="white-space: nowrap; text-align: right">34.63</td>
    <td style="white-space: nowrap; text-align: right">1.04x</td>
  </tr>

</table>


<iframe src="benchmarks/text/index_sparse_page__invoice__275_characters__comparison.html" title="Graphs for sparse page (invoice, 275 characters)" loading="lazy" style="width: 100%; height: 960px; border: 1px solid #ccc; background: white"></iframe>

[Open these graphs on their own page](benchmarks/text/index_sparse_page__invoice__275_characters__comparison.html)


### dense page (book, 2,623 characters)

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
    <td style="white-space: nowrap">one area</td>
    <td style="white-space: nowrap; text-align: right">15.75</td>
    <td style="white-space: nowrap; text-align: right">63.48 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;19.48%</td>
    <td style="white-space: nowrap; text-align: right">60.35 ms</td>
    <td style="white-space: nowrap; text-align: right">114.63 ms</td>
    <td style="white-space: nowrap; text-align: right">237</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">layout: true</td>
    <td style="white-space: nowrap; text-align: right">15.24</td>
    <td style="white-space: nowrap; text-align: right">65.63 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;23.41%</td>
    <td style="white-space: nowrap; text-align: right">61.43 ms</td>
    <td style="white-space: nowrap; text-align: right">126.49 ms</td>
    <td style="white-space: nowrap; text-align: right">229</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">default</td>
    <td style="white-space: nowrap; text-align: right">15.02</td>
    <td style="white-space: nowrap; text-align: right">66.56 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;26.38%</td>
    <td style="white-space: nowrap; text-align: right">61.78 ms</td>
    <td style="white-space: nowrap; text-align: right">139.96 ms</td>
    <td style="white-space: nowrap; text-align: right">226</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">whole page as an area</td>
    <td style="white-space: nowrap; text-align: right">14.78</td>
    <td style="white-space: nowrap; text-align: right">67.67 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;23.19%</td>
    <td style="white-space: nowrap; text-align: right">63.44 ms</td>
    <td style="white-space: nowrap; text-align: right">131.61 ms</td>
    <td style="white-space: nowrap; text-align: right">222</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">four areas</td>
    <td style="white-space: nowrap; text-align: right">13.70</td>
    <td style="white-space: nowrap; text-align: right">73.01 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;20.12%</td>
    <td style="white-space: nowrap; text-align: right">68.87 ms</td>
    <td style="white-space: nowrap; text-align: right">134.88 ms</td>
    <td style="white-space: nowrap; text-align: right">206</td>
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
    <td style="white-space: nowrap">one area</td>
    <td style="white-space: nowrap;text-align: right">15.75</td>
    <td>&nbsp;</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">layout: true</td>
    <td style="white-space: nowrap; text-align: right">15.24</td>
    <td style="white-space: nowrap; text-align: right">1.03x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">default</td>
    <td style="white-space: nowrap; text-align: right">15.02</td>
    <td style="white-space: nowrap; text-align: right">1.05x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">whole page as an area</td>
    <td style="white-space: nowrap; text-align: right">14.78</td>
    <td style="white-space: nowrap; text-align: right">1.07x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">four areas</td>
    <td style="white-space: nowrap; text-align: right">13.70</td>
    <td style="white-space: nowrap; text-align: right">1.15x</td>
  </tr>

</table>


<iframe src="benchmarks/text/index_dense_page__book__2_623_characters__comparison.html" title="Graphs for dense page (book, 2,623 characters)" loading="lazy" style="width: 100%; height: 960px; border: 1px solid #ccc; background: white"></iframe>

[Open these graphs on their own page](benchmarks/text/index_dense_page__book__2_623_characters__comparison.html)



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
| Run times | 2 s of warmup and 15 s of measurement per scenario, 2 min 51 s in total |
| Load | 1.29 at the start and 1.12 at the end (1-minute average) |