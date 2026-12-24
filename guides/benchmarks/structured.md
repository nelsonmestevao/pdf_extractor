# Kinds of extraction

This suite compares the time it takes to extract text, words, tables and page info.
Each call opens the file and reads the same page for a given input. Both word jobs return
the position of each word. One also returns its font.

Compare each median with `extract_text/3` on the same page. To see what font details
add, compare the two `extract_words/3` rows. Each time includes finding the data and
turning it into Elixir values. The suite does not time those steps on their own.
`extract_page_info/3` reads the page size without laying out the text.

The `:lines` and `:text` strategies can return different tables. Before timing the calls,
the suite checks how many tables each strategy finds and how many rows and columns each
table has.

- **Invoice**: the first page of `fatura.pdf`, with 52 words and a table. The default `:lines`
  strategies find one table with one row, the header, because the rows below it have no drawn
  borders. The `:text` strategies find those rows too, but in one table of 23 rows and 6
  columns that also takes in the text above the table.
- **Prose**: the seventh page of `frankenstein-mary-shelley.pdf`, the page with the most words
  in the book (484). It has no table. The `:lines` strategies find nothing. The `:text`
  strategies mistake the prose for one table of 37 rows and 7 columns. The time includes
  the work of returning that table.

These numbers come from one machine at one point in time. The end of the page says
[how they were measured](#how-this-was-measured), and the [overview](overview.md) explains how to
read them. The [full HTML report](benchmarks/structured/index.html) has a page with more graphs for
every scenario.

## Results



### invoice page (52 words, 1 table)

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
    <td style="white-space: nowrap">extract_page_info/3</td>
    <td style="white-space: nowrap; text-align: right">271.42</td>
    <td style="white-space: nowrap; text-align: right">3.68 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;23.97%</td>
    <td style="white-space: nowrap; text-align: right">3.43 ms</td>
    <td style="white-space: nowrap; text-align: right">8.17 ms</td>
    <td style="white-space: nowrap; text-align: right">1357</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_text/3</td>
    <td style="white-space: nowrap; text-align: right">35.67</td>
    <td style="white-space: nowrap; text-align: right">28.03 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;8.31%</td>
    <td style="white-space: nowrap; text-align: right">27.21 ms</td>
    <td style="white-space: nowrap; text-align: right">38.38 ms</td>
    <td style="white-space: nowrap; text-align: right">179</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_tables/3 (:lines, default)</td>
    <td style="white-space: nowrap; text-align: right">35.64</td>
    <td style="white-space: nowrap; text-align: right">28.06 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;9.35%</td>
    <td style="white-space: nowrap; text-align: right">27.14 ms</td>
    <td style="white-space: nowrap; text-align: right">41.76 ms</td>
    <td style="white-space: nowrap; text-align: right">179</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_words/3</td>
    <td style="white-space: nowrap; text-align: right">33.57</td>
    <td style="white-space: nowrap; text-align: right">29.79 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;8.94%</td>
    <td style="white-space: nowrap; text-align: right">29.03 ms</td>
    <td style="white-space: nowrap; text-align: right">40.82 ms</td>
    <td style="white-space: nowrap; text-align: right">168</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_words/3 (font: true)</td>
    <td style="white-space: nowrap; text-align: right">31.28</td>
    <td style="white-space: nowrap; text-align: right">31.97 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;7.88%</td>
    <td style="white-space: nowrap; text-align: right">31.38 ms</td>
    <td style="white-space: nowrap; text-align: right">45.18 ms</td>
    <td style="white-space: nowrap; text-align: right">157</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_tables/3 (:text)</td>
    <td style="white-space: nowrap; text-align: right">28.44</td>
    <td style="white-space: nowrap; text-align: right">35.16 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;9.06%</td>
    <td style="white-space: nowrap; text-align: right">34.46 ms</td>
    <td style="white-space: nowrap; text-align: right">52.60 ms</td>
    <td style="white-space: nowrap; text-align: right">143</td>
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
    <td style="white-space: nowrap">extract_page_info/3</td>
    <td style="white-space: nowrap;text-align: right">271.42</td>
    <td>&nbsp;</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_text/3</td>
    <td style="white-space: nowrap; text-align: right">35.67</td>
    <td style="white-space: nowrap; text-align: right">7.61x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_tables/3 (:lines, default)</td>
    <td style="white-space: nowrap; text-align: right">35.64</td>
    <td style="white-space: nowrap; text-align: right">7.62x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_words/3</td>
    <td style="white-space: nowrap; text-align: right">33.57</td>
    <td style="white-space: nowrap; text-align: right">8.09x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_words/3 (font: true)</td>
    <td style="white-space: nowrap; text-align: right">31.28</td>
    <td style="white-space: nowrap; text-align: right">8.68x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_tables/3 (:text)</td>
    <td style="white-space: nowrap; text-align: right">28.44</td>
    <td style="white-space: nowrap; text-align: right">9.54x</td>
  </tr>

</table>


<iframe src="benchmarks/structured/index_invoice_page__52_words__1_table__comparison.html" title="Graphs for invoice page (52 words, 1 table)" loading="lazy" style="width: 100%; height: 960px; border: 1px solid #ccc; background: white"></iframe>

[Open these graphs on their own page](benchmarks/structured/index_invoice_page__52_words__1_table__comparison.html)


### prose page (484 words, no table)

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
    <td style="white-space: nowrap">extract_page_info/3</td>
    <td style="white-space: nowrap; text-align: right">176.14</td>
    <td style="white-space: nowrap; text-align: right">5.68 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;20.98%</td>
    <td style="white-space: nowrap; text-align: right">5.36 ms</td>
    <td style="white-space: nowrap; text-align: right">10.65 ms</td>
    <td style="white-space: nowrap; text-align: right">881</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_tables/3 (:lines, default)</td>
    <td style="white-space: nowrap; text-align: right">16.00</td>
    <td style="white-space: nowrap; text-align: right">62.48 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;22.82%</td>
    <td style="white-space: nowrap; text-align: right">58.81 ms</td>
    <td style="white-space: nowrap; text-align: right">124.74 ms</td>
    <td style="white-space: nowrap; text-align: right">81</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_text/3</td>
    <td style="white-space: nowrap; text-align: right">14.73</td>
    <td style="white-space: nowrap; text-align: right">67.90 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;23.09%</td>
    <td style="white-space: nowrap; text-align: right">63.55 ms</td>
    <td style="white-space: nowrap; text-align: right">127.63 ms</td>
    <td style="white-space: nowrap; text-align: right">74</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_words/3</td>
    <td style="white-space: nowrap; text-align: right">11.55</td>
    <td style="white-space: nowrap; text-align: right">86.61 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;15.95%</td>
    <td style="white-space: nowrap; text-align: right">83.20 ms</td>
    <td style="white-space: nowrap; text-align: right">145.70 ms</td>
    <td style="white-space: nowrap; text-align: right">58</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_tables/3 (:text)</td>
    <td style="white-space: nowrap; text-align: right">8.93</td>
    <td style="white-space: nowrap; text-align: right">112.01 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;14.56%</td>
    <td style="white-space: nowrap; text-align: right">108.02 ms</td>
    <td style="white-space: nowrap; text-align: right">179.19 ms</td>
    <td style="white-space: nowrap; text-align: right">45</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_words/3 (font: true)</td>
    <td style="white-space: nowrap; text-align: right">8.25</td>
    <td style="white-space: nowrap; text-align: right">121.24 ms</td>
    <td style="white-space: nowrap; text-align: right">&plusmn;14.12%</td>
    <td style="white-space: nowrap; text-align: right">116.64 ms</td>
    <td style="white-space: nowrap; text-align: right">176.77 ms</td>
    <td style="white-space: nowrap; text-align: right">42</td>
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
    <td style="white-space: nowrap">extract_page_info/3</td>
    <td style="white-space: nowrap;text-align: right">176.14</td>
    <td>&nbsp;</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_tables/3 (:lines, default)</td>
    <td style="white-space: nowrap; text-align: right">16.00</td>
    <td style="white-space: nowrap; text-align: right">11.01x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_text/3</td>
    <td style="white-space: nowrap; text-align: right">14.73</td>
    <td style="white-space: nowrap; text-align: right">11.96x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_words/3</td>
    <td style="white-space: nowrap; text-align: right">11.55</td>
    <td style="white-space: nowrap; text-align: right">15.26x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_tables/3 (:text)</td>
    <td style="white-space: nowrap; text-align: right">8.93</td>
    <td style="white-space: nowrap; text-align: right">19.73x</td>
  </tr>

  <tr>
    <td style="white-space: nowrap">extract_words/3 (font: true)</td>
    <td style="white-space: nowrap; text-align: right">8.25</td>
    <td style="white-space: nowrap; text-align: right">21.35x</td>
  </tr>

</table>


<iframe src="benchmarks/structured/index_prose_page__484_words__no_table__comparison.html" title="Graphs for prose page (484 words, no table)" loading="lazy" style="width: 100%; height: 960px; border: 1px solid #ccc; background: white"></iframe>

[Open these graphs on their own page](benchmarks/structured/index_prose_page__484_words__no_table__comparison.html)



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
| Run times | 2 s of warmup and 5 s of measurement per scenario, 1 min 25 s in total |
| Load | 1.73 at the start and 1.29 at the end (1-minute average) |